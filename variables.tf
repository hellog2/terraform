variable "vpc_id" {
    default = "95974"
}

variable "subnet_ids" {
    type = list(string)
    default = ["247834", "247837"]
}

variable "subnet_lb_ids" {
    type = list(string)
    default = ["247838","247841"]
}

variable "nas_id"{
    default = "28870557"
}

variable "inbound_rules_default" {
    default = [
        { protocol = "TCP", ip = "10.10.210.0/24", port = "8080-8083", desc = "lb(KR-1) - was"},
        { protocol = "TCP", ip = "10.10.211.0/24", port = "8080-8083", desc = "lb(KR-2) - was"},
        { protocol = "TCP", ip = "10.10.10.7/32", port = "22022", desc = "ansible - was"}
    ]
}

variable "outbound_rules_default" {
    default = [
        { protocol = "TCP", ip = "0.0.0.0/0", port = "443", desc = "external https"},
        { protocol = "TCP", ip = "10.10.10.7/32", port = "6100", desc = "was - scouter"},
        { protocol = "UDP", ip = "10.10.10.7/32", port = "6100", desc = "was - scouter"}
    ]
}

variable "server_key" {
    default = "jwkim-cloit"
}

variable "server_image" {
    default = "Rocky Linux 8.10"
}

variable "service_groups" {

}

variable "service_name" {
  
}