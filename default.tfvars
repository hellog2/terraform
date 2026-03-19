service_name = "tbox"

service_groups = {
  "front" = { 
    "web" = { 
        server_count = 2
        cpu          = 4
        memory       = 8
        tomcat_count = { "pc" : 2, "mobile" : 2 }
    },
    "api" = {
        server_count = 2
        cpu          = 4
        memory       = 8
        tomcat_count = { "api" : 4 }
        outbound_rules = [
            { protocol = "TCP", ip = "10.10.10.7/32", port = "3306", desc = "was - db"}
        ]
    }
  },
  "onestop" = { 
    "web" = { 
        server_count = 2
        cpu          = 4
        memory       = 8
        tomcat_count = { "pc" : 2, "mobile" : 2 }
    },
    "api" = {
        server_count = 2
        cpu          = 4
        memory       = 8
        tomcat_count = { "api" : 4 }
        outbound_rules = [
            { protocol = "TCP", ip = "10.10.10.7/32", port = "3306", desc = "was - db"}
        ]
    }
  },
  "admin" = { 
    "web" = { 
        server_count = 2
        cpu          = 4
        memory       = 8
        tomcat_count = { "admin" : 1, "batch" : 1 }
    }
  }
}