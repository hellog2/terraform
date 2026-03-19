# 서버 생성 전 이미지 ID 확인
data "ncloud_server_image_numbers" "server_image" {
    server_image_name = "rocky-8.10-base"
    filter {
        name = "hypervisor_type"
        values = ["KVM"]
    }
}

# 서버 생성 전 스펙 코드 확인
data "ncloud_server_specs" "server_spec" {
    filter {
        name = "hypervisor_type"
        values = ["KVM"]
    }
}

# 기본 ACG 생성
resource "ncloud_access_control_group" "default-acg" {
    name = "${var.service_name}-acg"
    description = "${var.service_name} 기본 ACG"
    vpc_no = var.vpc_id
}

# 기본 ACG 정책 생성
resource "ncloud_access_control_group_rule" "default-acg-rule"{
    access_control_group_no = ncloud_access_control_group.default-acg.id

    dynamic "inbound" {
        for_each = var.inbound_rules_default
        content {
            protocol = inbound.value.protocol
            ip_block = inbound.value.ip
            port_range = inbound.value.port
            description = inbound.value.desc
        }
    }

    dynamic "outbound" {
        for_each = var.outbound_rules_default
        content {
            protocol = outbound.value.protocol
            ip_block = outbound.value.ip
            port_range = outbound.value.port
            description = outbound.value.desc
        }
    }
}

resource "ncloud_access_control_group" "service-acg" {
    for_each = local.acg_map

    name = "${var.service_name}-${each.key}-acg"
    vpc_no = var.vpc_id
}

resource "ncloud_access_control_group_rule" "service-acg-rule" {
    for_each = ncloud_access_control_group.service-acg

    access_control_group_no = each.value.id

    dynamic "inbound" {
        for_each = local.acg_map[each.key].inbound_rules
        content {
          protocol = inbound.value.protocol
          ip_block = inbound.value.ip
          port_range = inbound.value.port
          description = inbound.value.desc
        } 
    }

    dynamic "outbound" {
        for_each = local.acg_map[each.key].outbound_rules
        content {
          protocol = outbound.value.protocol
          ip_block = outbound.value.ip
          port_range = outbound.value.port
          description = outbound.value.desc
        } 
    }
}

# NIC 관리
resource "ncloud_network_interface" "server_nic" {
    for_each = {for s in local.server_list : s.name => s}

    name = each.key
    subnet_no = var.subnet_ids[each.value.index % 2]
    access_control_groups = [
        ncloud_access_control_group.default-acg.id,
        ncloud_access_control_group.service-acg[each.value.group_id].id
    ]
}

# 서버 관리
resource "ncloud_server" "server_kvm" {
    for_each = { for s in local.server_list : s.name => s }

    name = each.key
    server_spec_code = each.value.spec_code
    login_key_name = var.server_key
    subnet_no = var.subnet_ids[each.value.index % 2]
    server_image_number = data.ncloud_server_image_numbers.server_image.image_number_list.0.server_image_number

    network_interface {
      network_interface_no = ncloud_network_interface.server_nic[each.key].id
      order = 0
    }
}

# NAS 관리
resource "ncloud_nas_volume" "nas_managed"{
    volume_name_postfix = "g1mon"
    volume_size = 500
    volume_allotment_protocol_type = "NFS"
    server_instance_no_list = [ for s in ncloud_server.server_kvm : s.id ]

    lifecycle {
      ignore_changes = [ 
        volume_name_postfix
       ]
    }
}

resource "ncloud_lb" "lb_managed"{
    for_each = { for g in local.master_group_list : g.id => g }

    name = "${var.service_name}-${each.key}-lb"
    network_type = "PUBLIC"
    type = "APPLICATION"
    subnet_no_list = var.subnet_lb_ids
}

resource "ncloud_lb_target_group" "tg_managed"{
    for_each = { for t in local.tg_list : t.id => t }

    name = "${var.service_name}-${each.key}-tg"
    protocol = "HTTP"
    target_type = "VSVR"
    port = each.value.port
    vpc_no = var.vpc_id

    health_check {
        protocol       = "HTTP"
        http_method    = "GET"
        url_path       = "/health"
        cycle          = 10
        up_threshold   = 2
        down_threshold = 2
    }
}

resource "ncloud_lb_target_group_attachment" "tg_attach" {
    for_each = ncloud_lb_target_group.tg_managed

    target_group_no = each.value.target_group_no

    # 서버들 중 해당 서비스 그룹에 속하고, 
    # so_name이 'batch'인 경우 "-01" 서버만 선택하는 마법의 로직
    target_no_list = [
        for s_name, s_val in ncloud_server.server_kvm : s_val.id
        if (
            can(regex("^${var.service_name}-${local.tg_map[each.key].s_key}-${local.tg_map[each.key].g_key}-", s_name)) &&
            (local.tg_map[each.key].so_name == "batch" ? can(regex("-01$", s_name)) : true)
        )
    ]
}

locals {
    memory_unit = 1024 * 1024 * 1024

    # 1. [중요] 모든 데이터의 근원 (딱 한 번만 flatten)
    # 서비스 대-중 항목별 기본 정보와 설정값을 한 곳에 모음
    master_group_list = flatten([
        for s_key, s_val in var.service_groups : [
            for g_key, g_val in s_val : {
            id             = "${s_key}-${g_key}"
            s_key          = s_key
            g_key          = g_key
            cpu            = g_val.cpu
            memory         = g_val.memory
            server_count   = g_val.server_count
            tomcat_count   = lookup(g_val, "tomcat_count", {})
            inbound_rules  = lookup(g_val, "inbound_rules", [])
            outbound_rules = lookup(g_val, "outbound_rules", [])
            }
        ]
    ])

    # 2. 스펙 코드 맵 (master_group_list 기반)
    group_specs = {
        for g in local.master_group_list : g.id => [
            for spec in data.ncloud_server_specs.server_spec.server_spec_list : spec.server_spec_code
            if (
            spec.cpu_count   == g.cpu &&
            spec.memory_size == (g.memory * local.memory_unit) &&
            can(regex("a$", spec.server_spec_code))
            )
        ][0]
    }

    # 3. 서버 리스트 (master_group_list 기반)
    server_list = flatten([
        for g in local.master_group_list : [
            for i in range(g.server_count) : {
            name             = "${var.service_name}-${g.id}-${format("%02d", i + 1)}"
            group_id         = g.id
            spec_code        = local.group_specs[g.id]
            index            = i
            service_sub_name = g.s_key
            service_min_name = g.g_key
            }
        ]
    ])

    # 4. ACG 맵 (master_group_list 기반)
    acg_map = {
        for g in local.master_group_list : g.id => {
            inbound_rules  = g.inbound_rules
            outbound_rules = g.outbound_rules
        }
    }

    # 5. 타겟 그룹 리스트 (master_group_list 기반)
    tg_list = flatten([
        for g in local.master_group_list : [
            for idx, so_name in keys(g.tomcat_count) : [
            for i in range(g.tomcat_count[so_name]) : {
                id      = "${g.id}-${8080 + (idx * 2) + i}"
                s_key   = g.s_key
                g_key   = g.g_key
                so_name = so_name
                port    = 8080 + (idx * 2) + i
            }
            ]
        ]
    ])

    tg_map = { for t in local.tg_list : t.id => t }
}