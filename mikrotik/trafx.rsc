# trafx - TrafX Access Server (trafx-socks) on MikroTik RouterOS 7: install, locations, host names.
# By TrafX Cloud - https://trafx.cloud - https://t.me/trafxcloud
# Touches only what trafx-socks made (comment starting with "trafx-socks", envs ENV_TRAFX_SOCKS).
#
# Load (once; the scheduler loads it again after every reboot):
#   /tool fetch url="https://raw.githubusercontent.com/TrafXCloud/trafx-access-server/main/mikrotik/trafx.rsc" dst-path=trafx.rsc
#   /import file-name=trafx.rsc
#   /system scheduler add name=trafx-load start-time=startup on-event="/import file-name=trafx.rsc"
# Use (start every terminal line with ":global trafx;", without it $trafx silently does nothing):
#   :global trafx; $trafx help
#
# Install, update and uninstall run the install.rsc / update.rsc / uninstall.rsc of the same
# repository. :global trafxRepo "local" uses files already on the router instead
# (trafx-socks-install.rsc, trafx-socks-update.rsc, trafx-socks-uninstall.rsc).

:global trafx do={
  :local ctName "trafx-socks"
  :local mark "trafx-socks"
  :local ocMark "trafx-socks ocserv"
  :local ikMark "trafx-socks ikev2"
  :local certMark "trafx-socks cert"
  :local envList "ENV_TRAFX_SOCKS"
  :local inIP "172.31.250.2"
  :local outIP "172.31.250.3"
  :local repo "https://raw.githubusercontent.com/TrafXCloud/trafx-access-server/ikev2-test/mikrotik"
  :local maxLoc 10

  # args typed in the console arrive as num/ip types; keep everything as strings
  :local cmd [:tostr $1]
  :local sub [:tostr $2]
  :local a3 [:tostr $3]
  :local a4 [:tostr $4]
  :local a5 [:tostr $5]

  # ---- helpers (a helper sees only its own arguments) ----
  # value of an env of trafx-socks, "" when not set
  :local envGet do={
    :local r ""
    :foreach e in=[/container envs find where list="ENV_TRAFX_SOCKS" and key=$1] do={ :set r [/container envs get $e value] }
    :return $r
  }
  # set (or add) an env; an empty value removes it
  :local envSet do={
    :local f [/container envs find where list="ENV_TRAFX_SOCKS" and key=$1]
    :if ([:len [:tostr $2]] = 0) do={ /container envs remove $f; :return "" }
    :if ([:len $f] > 0) do={ /container envs set $f value=[:tostr $2] } else={ /container envs add list="ENV_TRAFX_SOCKS" key=$1 value=[:tostr $2] }
    :return ""
  }
  # "a;b;c" -> array (no empty items)
  :local split do={
    :local out [:toarray ""]
    :local rest [:tostr $1]
    :while ([:len $rest] > 0) do={
      :local it $rest
      :local s [:find $rest ";"]
      :if ([:typeof $s] = "nil") do={ :set rest "" } else={ :set it [:pick $rest 0 $s]; :set rest [:pick $rest ($s + 1) [:len $rest]] }
      :if ([:len $it] > 0) do={ :set out ($out, $it) }
    }
    :return $out
  }
  # group id of an exit: lower case, other characters "-", no leading "to-" (as install.rsc)
  :local mkGid do={
    :local upper "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
    :local lower "abcdefghijklmnopqrstuvwxyz"
    :local ok "abcdefghijklmnopqrstuvwxyz0123456789_-"
    :local g ""
    :local t [:tostr $1]
    :if ([:len $t] = 0) do={ :return "" }
    :for i from=0 to=([:len $t] - 1) do={
      :local ch [:pick $t $i]
      :local up [:find $upper $ch]
      :if ([:typeof $up] != "nil") do={ :set ch [:pick $lower $up] }
      :if ([:typeof [:find $ok $ch]] = "nil") do={ :set ch "-" }
      :set g ($g . $ch)
    }
    :if ([:pick $g 0 3] = "to-") do={ :set g [:pick $g 3 [:len $g]] }
    :return $g
  }
  # env key of a location's host name: OCSERV_VHOST_<id>, "-" as "_" (the image reads [A-Za-z0-9_])
  :local vhKeyOf do={
    :local k ""
    :local t [:tostr $1]
    :if ([:len $t] = 0) do={ :return "OCSERV_VHOST_" }
    :for i from=0 to=([:len $t] - 1) do={
      :local ch [:pick $t $i]
      :if ($ch = "-") do={ :set ch "_" }
      :set k ($k . $ch)
    }
    :return ("OCSERV_VHOST_" . $k)
  }
  # "up" = an active route that is not a blackhole (a kill route is active when the tunnel is down)
  :local isUp do={
    :local all [:len [/ip route find where routing-table=$1 active]]
    :local bh [:len [/ip route find where routing-table=$1 active blackhole]]
    :return ($all > $bh)
  }
  # older versions have a status string instead of the running flag
  :local ctRunning do={
    :local r false
    :do { :set r [/container get $1 running] } on-error={
      :do { :local st [:tostr [/container get $1 status]]; :set r ($st = "running" || $st = "stopping") } on-error={}
    }
    :return $r
  }
  # fetch <url> to <file> (or use the file on the router when trafxRepo is "local"), then import it
  :local runFile do={
    :global trafxRepo
    :if ([:tostr $trafxRepo] != "local") do={
      :do { /tool fetch url=$1 dst-path=$2 } on-error={ :error ("cannot download " . $1 . "; check the router's DNS and internet") }
      :delay 1s
    }
    :if ([:len [/file find where name=$2]] = 0) do={ :error ("file " . $2 . " not found") }
    /import file-name=$2
    :return ""
  }

  :if ([:len $cmd] = 0 || $cmd = "help") do={
    :put "TrafX Access Server | https://trafx.cloud | https://t.me/trafxcloud"
    :put "\$trafx list                               (status: proxy, OpenConnect, locations, host names)"
    :put "\$trafx install <panel-ip> <secret>        (checklist only, changes nothing)"
    :put "\$trafx install apply <panel-ip> <secret>  (SOCKS5 on port 1080; the secret of the NAS in the panel)"
    :put "each service on its own, settings are kept while it is off:"
    :put "\$trafx socks on|off                       (SOCKS5 with HTTP / HTTPS)"
    :put "\$trafx oc apply <host> <email> [group|host] (OpenConnect / AnyConnect, Let's Encrypt certificate for <host>)"
    :put "\$trafx oc apply                           (OpenConnect with its last settings, else a self-signed certificate)"
    :put "\$trafx oc off"
    :put "\$trafx ikev2 apply <host> [email]         (IKEv2 for the phone's / Windows' own VPN; the router's own IKEv2 /"
    :put "                                          IPsec and L2TP-with-IPsec must be off; the email is for Let's Encrypt)"
    :put "\$trafx ikev2 off"
    :put "more settings:"
    :put "\$trafx cert separate|shared               (separate: a certificate for each host name; shared: one with all names)"
    :put "\$trafx oc mode group|host                 (group: locations in the AnyConnect Group menu, host name optional;"
    :put "                                          host: no menu, each location only by its own host name)"
    :put "\$trafx oc speed on|off                    (on: each user gets the panel's speed, fair use too; when the panel"
    :put "                                          changes a user's speed, that user is disconnected once)"
    :put "\$trafx ikev2 exit <table|none>            (where IKEv2 users go out)"
    :put "\$trafx ikev2 speed on|off                 (on, the default: each user gets the panel's speed, fair use too;"
    :put "                                          a change in the panel works at once, without a disconnect)"
    :put "\$trafx location add <exit> <name> [host]  (exit = routing table or tunnel interface; host e.g. de-oc.example.com)"
    :put "\$trafx location del <id>"
    :put "\$trafx location host <id> <host|none>    (users who connect to the host get this location directly)"
    :put "\$trafx location default <name|none>      (the entry without a location; none = first location is the default)"
    :put "\$trafx direct <address-list|none>        (e.g. IR: Iranian sites skip the location tunnels and go direct)"
    :put "\$trafx exit <table|none>                  (where SOCKS5 users and the entry without a location go out)"
    :put "\$trafx socks exit <table|none>            (SOCKS5 / HTTP / HTTPS only; the entry without a location keeps its exit)"
    :put "\$trafx oc exit <table|none|socks>         (the entry without a location only; socks = as SOCKS5 again)"
    :put "\$trafx socks port <port>                  (SOCKS5 / HTTP / HTTPS port on the router, default 1080)"
    :put "\$trafx http on|off                        (HTTP proxy on the SOCKS5 port)"
    :put "\$trafx https on [host] [email] | off      (HTTPS proxy on the SOCKS5 port; without a host, the OpenConnect one)"
    :put "\$trafx update [image]                     (latest image, or the given one, e.g. ...:0.5.0-ocserv; settings kept)"
    :put "\$trafx uninstall [apply]                  (without apply only lists)"
    :put "turning a service on or off, location add/del/host, oc mode/speed, ikev2 speed, cert, http and https restart the program: connected users reconnect in a few seconds"
    :return ""
  }

  # without the container package /container does not exist: every command below would stop with "bad command name"
  :if ([:len [/system package find where name="container"]] = 0) do={
    :local v [/system resource get version]
    :if ([:typeof [:find $v " "]] = "num") do={ :set v [:pick $v 0 [:find $v " "]] }
    :local ar [/system resource get architecture-name]
    :local sfx ""
    :if ($ar != "x86_64" && $ar != "x86") do={ :set sfx ("-" . $ar) }
    :put "the container package is not installed. Get it (same version as RouterOS), then reboot:"
    :put ("  /tool fetch url=\"https://download.mikrotik.com/routeros/" . $v . "/container-" . $v . $sfx . ".npk\"")
    :put "  /system reboot"
    :put "then turn containers on (it asks for a power cycle or the reset button within 5 minutes):"
    :put "  /system device-mode update container=yes"
    :return ""
  }

  # ---- state ----
  :local installed ([:len [/container find where name=$ctName]] > 0)
  :local oc ([$envGet "OCSERV_ENABLED"] = "1")
  :local pubIP [$envGet "NAS_IP"]
  :local ocPool [$envGet "OCSERV_POOL"]
  :if ([:len $ocPool] = 0) do={ :set ocPool "10.20.0.0/16" }
  :local ik ([$envGet "IKEV2_ENABLED"] = "1")
  :local socksOn ([$envGet "SOCKS_ENABLED"] != "0")
  :local httpsOn ([$envGet "HTTPS_ENABLED"] = "1")
  # the image with ocserv, strongSwan and Let's Encrypt is installed (SOCKS5 alone has a small one)
  :local full ($oc || $ik || $httpsOn)
  :local sep ([$envGet "ACME_SEPARATE"] = "1")
  :local ikPool [$envGet "IKEV2_POOL"]
  :local ocHost [$envGet "OCSERV_HOST"]
  :local acmeMail [$envGet "ACME_EMAIL"]
  :local hostMode ([$envGet "OCSERV_LOCATION_MODE"] = "host")
  # exit of the entry without a location: "" = the same as SOCKS5, "direct", or a routing table
  :local ocExitEnv [$envGet "TRAFX_OC_EXIT"]
  # locations: parallel arrays from OCSERV_LOCATIONS ("id:Name:pool;...") and
  # TRAFX_OC_LOCATIONS ("exit=Name;...", same order, written by install.rsc and this tool)
  :local lGid [:toarray ""]
  :local lName [:toarray ""]
  :local lPool [:toarray ""]
  :local lExit [:toarray ""]
  :foreach it in=[$split [$envGet "OCSERV_LOCATIONS"]] do={
    :local c1 [:find $it ":"]
    :if ([:typeof $c1] != "nil") do={
      :local t [:pick $it ($c1 + 1) [:len $it]]
      :local c2 [:find $t ":"]
      :if ([:typeof $c2] != "nil") do={
        :local p [:pick $t ($c2 + 1) [:len $t]]
        :if ([:typeof [:find $p ":"]] != "nil") do={ :set p [:pick $p 0 [:find $p ":"]] }
        :set lGid ($lGid, [:pick $it 0 $c1])
        :set lName ($lName, [:pick $t 0 $c2])
        :set lPool ($lPool, $p)
      }
    }
  }
  :foreach it in=[$split [$envGet "TRAFX_OC_LOCATIONS"]] do={
    :local eq [:find $it "="]
    :if ([:typeof $eq] != "nil") do={ :set lExit ($lExit, [:pick $it 0 $eq]) } else={ :set lExit ($lExit, $it) }
  }
  :local nLoc [:len $lGid]
  # host names: pool -> host, from OCSERV_VHOST_* ("host=pool")
  :local vhHost ({})
  :local vhKey ({})
  :local otherVh [:toarray ""]
  :foreach e in=[/container envs find where list=$envList and key~"^OCSERV_VHOST_"] do={
    :local v [/container envs get $e value]
    :local eq [:find $v "="]
    :if ([:typeof $eq] != "nil") do={
      :local p [:pick $v ($eq + 1) [:len $v]]
      :set ($vhHost->$p) [:pick $v 0 $eq]
      :set ($vhKey->$p) [/container envs get $e key]
    }
  }
  # index of a location by id, exit or name; -1 when none
  :local findLoc -1
  :if ([:len $a3] > 0 && $nLoc > 0) do={
    :for i from=0 to=($nLoc - 1) do={
      :if ($findLoc < 0 && (($lGid->$i) = $a3 || ($lExit->$i) = $a3 || ($lName->$i) = $a3)) do={ :set findLoc $i }
    }
  }
  # the routing table a location's pool is marked to (from its mangle rule)
  :local locTable do={
    :local r ""
    :foreach m in=[/ip firewall mangle find where action="mark-routing" src-address=$1 comment~"^trafx-socks"] do={ :set r [/ip firewall mangle get $m new-routing-mark] }
    :return $r
  }
  # destinations in address list $1 skip the tunnels: every exit / location
  # rule of ours gets dst-address-list=!$1 ("" = all traffic to the tunnel)
  :local applyDirect do={
    :foreach m in=[/ip firewall mangle find where action="mark-routing" and comment~"^trafx-socks"] do={
      :if ([:len [:tostr $1]] > 0) do={
        /ip firewall mangle set $m dst-address-list=("!" . $1)
      } else={
        /ip firewall mangle unset $m dst-address-list
      }
    }
    :return ""
  }
  # mark-routing rule of a source ($1 address or pool) to table $2 ("" = no rule: direct), comment $3
  :local setExit do={
    /ip firewall mangle remove [find where comment=$3 and action="mark-routing" and src-address=$1]
    :if ([:len [:tostr $2]] > 0) do={ /ip firewall mangle add chain=prerouting action=mark-routing new-routing-mark=$2 passthrough=no src-address=$1 dst-address-type=!local comment=$3 }
    :return ""
  }
  # stop and start the container, waiting for each step; envs are read at start
  :local restart do={
    :local ids [/container find where name="trafx-socks"]
    :if ([:len $ids] = 0) do={ :return false }
    :local id [:pick $ids 0]
    :local run do={
      :local r false
      :do { :set r [/container get $1 running] } on-error={
        :do { :local st [:tostr [/container get $1 status]]; :set r ($st = "running" || $st = "stopping") } on-error={}
      }
      :return $r
    }
    :put "trafx-socks: restarting the program..."
    :do { /container stop $id } on-error={}
    :local n 0
    :while ([$run $id] and $n < 60) do={ :delay 1s; :set n ($n + 1) }
    :local up false
    :for i from=1 to=40 do={
      :if (!$up) do={
        :do { /container start $id } on-error={}
        :delay 3s
        :if ([$run $id]) do={ :set up true }
      }
    }
    :if ($up) do={ :put "trafx-socks: running again (a new certificate, if one is needed, takes up to a minute: \$trafx list)" } else={ :put "trafx-socks: did not start; see /log print where message~\"trafx\"" }
    :return $up
  }
  # write the location arrays back to the envs
  :local saveLocs do={
    :local envSet do={
      :local f [/container envs find where list="ENV_TRAFX_SOCKS" and key=$1]
      :if ([:len [:tostr $2]] = 0) do={ /container envs remove $f; :return "" }
      :if ([:len $f] > 0) do={ /container envs set $f value=[:tostr $2] } else={ /container envs add list="ENV_TRAFX_SOCKS" key=$1 value=[:tostr $2] }
      :return ""
    }
    :local s1 ""
    :local s2 ""
    :if ([:len $gids] > 0) do={ :for i from=0 to=([:len $gids] - 1) do={
      :if ([:len $s1] > 0) do={ :set s1 ($s1 . ";"); :set s2 ($s2 . ";") }
      :set s1 ($s1 . ($gids->$i) . ":" . ($names->$i) . ":" . ($pools->$i))
      :set s2 ($s2 . ($exits->$i) . "=" . ($names->$i))
    } }
    [$envSet "OCSERV_LOCATIONS" $s1]
    [$envSet "TRAFX_OC_LOCATIONS" $s2]
    :return ""
  }
  # a host name must point to the router, or Let's Encrypt fails for every name of the certificate
  :local checkHost do={
    :local h [:tostr $1]
    :local want [:tostr $2]
    :if ([:len $h] < 4 || [:typeof [:find $h "."]] = "nil" || [:typeof [:find $h " "]] != "nil" || [:typeof [:find $h "="]] != "nil" || [:typeof [:find $h ";"]] != "nil") do={ :return ("bad host name " . $h) }
    :local got ""
    :do { :set got [:tostr [:resolve $h]] } on-error={}
    :if ([:len $got] = 0) do={ :return ($h . " does not resolve; make an A record to " . $want . " (Cloudflare: DNS only, grey cloud)") }
    :if ($got != $want) do={ :return ($h . " points to " . $got . ", not to this router " . $want . " (Cloudflare: DNS only, grey cloud)") }
    :return ""
  }

  # port 80 for Let's Encrypt: "" when it is ours or free, else what has it
  :local check80 do={
    :if ([:len [/ip firewall nat find where chain=dstnat and dst-port="80" and comment~"^trafx-socks"]] > 0) do={ :return "" }
    :foreach s in=[/ip service find where port=80 and !disabled and !dynamic] do={ :return ("router service " . [/ip service get $s name] . " uses port 80, which Let's Encrypt needs; move it first, e.g. /ip service set " . [/ip service get $s name] . " port=8080") }
    :if ([:len [/ip firewall nat find where chain=dstnat and dst-port="80" and !disabled]] > 0) do={ :return "port 80 is already forwarded by another NAT rule; Let's Encrypt needs it" }
    :return ""
  }
  # adds or removes the port 80 rule ($1 router address, $2 container, $3 comment) as the
  # settings need it: a service with a certificate, or xui sharing ours (as install.rsc)
  :local set80 do={
    :local env do={
      :local r ""
      :foreach e in=[/container envs find where list="ENV_TRAFX_SOCKS" and key=$1] do={ :set r [/container envs get $e value] }
      :return $r
    }
    :local need false
    :if ([:len [$env "ACME_EMAIL"]] > 0) do={
      :if ([$env "OCSERV_ENABLED"] = "1" && [:len [$env "OCSERV_HOST"]] > 0) do={ :set need true }
      :if ([$env "IKEV2_ENABLED"] = "1" || [$env "HTTPS_ENABLED"] = "1" || [:len [$env "OCSERV_VHOST_XUI"]] > 0) do={ :set need true }
    }
    :local rs [/ip firewall nat find where chain=dstnat and dst-port="80" and comment~"^trafx-socks"]
    :if (!$need) do={ /ip firewall nat remove $rs }
    :if ($need && [:len $rs] = 0) do={ /ip firewall nat add chain=dstnat action=dst-nat protocol=tcp dst-address=$1 dst-port=80 to-addresses=$2 to-ports=80 comment=$3 }
    :return ""
  }
  :local badMail do={ :return ([:typeof [:find [:tostr $1] "@"]] = "nil" || [:typeof [:find [:tostr $1] "."]] = "nil") }

  # ---- list ----
  :if ($cmd = "list") do={
    :if (!$installed) do={ :put "trafx-socks is not installed: \$trafx install <panel-ip> <secret>"; :return "" }
    :local id [:pick [/container find where name=$ctName] 0]
    :local st "STOPPED"
    :if ([$ctRunning $id]) do={ :set st "running" }
    :local img ""
    :do { :set img [:tostr [/container get $id remote-image]] } on-error={}
    :put ("program: " . $st . "  " . $img)
    :put ("panel: " . [$envGet "RADIUS_SERVER"] . "  NAS ip: " . $pubIP)
    :local pa ""
    :foreach l in=[/log find where message~"accounting-on"] do={ :set pa [/log get $l message] }
    :if ([:len $pa] > 0) do={ :put ("  last panel answer in the log: " . $pa) }
    :local sp ""
    :foreach r in=[/ip firewall nat find where comment=$mark and chain=dstnat and protocol="tcp"] do={ :set sp [:tostr [/ip firewall nat get $r dst-port]] }
    :local px "SOCKS5"
    :if ([$envGet "HTTP_ENABLED"] = "1") do={ :set px ($px . " + HTTP") }
    :if ([$envGet "HTTPS_ENABLED"] = "1") do={ :set px ($px . " + HTTPS") }
    :if ($httpsOn && [:len [$envGet "HTTPS_HOST"]] > 0) do={ :set px ($px . " (HTTPS host " . [$envGet "HTTPS_HOST"] . ")") }
    :if ($socksOn) do={ :put ("proxy: " . $px . " on " . $pubIP . ":" . $sp) } else={ :put "proxy: SOCKS5 / HTTP / HTTPS off  (\$trafx socks on)" }
    :local ex "direct (router's own internet)"
    :foreach m in=[/ip firewall mangle find where comment=$mark and action="mark-routing"] do={
      :local t [/ip firewall mangle get $m new-routing-mark]
      :local u "DOWN"
      :if ([$isUp $t]) do={ :set u "up" }
      :set ex ($t . "  " . $u)
    }
    :if ($socksOn) do={ :put ("exit: " . $ex . "  (SOCKS5 / HTTP / HTTPS: \$trafx socks exit <table|none>)") }
    :local dl [$envGet "TRAFX_DIRECT"]
    :if ([:len $dl] > 0) do={
      :local dn [:len [/ip firewall address-list find where list=$dl]]
      :put ("direct: destinations in address list " . $dl . " (" . $dn . " entries) skip the tunnels  (\$trafx direct none)")
      :if ($dn = 0) do={ :put ("  WARNING: address list " . $dl . " is empty: everything goes to the tunnels") }
    } else={ :put "direct: off, all traffic of a location goes out its tunnel  (\$trafx direct <address-list>)" }
    :if ([:len $acmeMail] > 0 && $full) do={
      :local cl ""
      :foreach l in=[/log find where message~"== certificate (ok|FAILED|for:)"] do={ :set cl ("; last log: " . [/log get $l message]) }
      :if ($sep) do={ :put ("certificates: Let's Encrypt, one for each host name" . $cl) } else={ :put ("certificate: Let's Encrypt, one with all host names  (\$trafx cert separate)" . $cl) }
    }
    :if ($ik) do={
      :local ikx [$locTable $ikPool]
      :if ([:len $ikx] = 0) do={ :set ikx "direct" } else={ :if ([$isUp $ikx]) do={ :set ikx ($ikx . "  up") } else={ :set ikx ($ikx . "  DOWN") } }
      :put ("IKEv2: " . [$envGet "IKEV2_HOST"] . " (UDP 500, 4500)  exit " . $ikx . "  pool " . $ikPool)
      :if ([$envGet "IKEV2_SPEED_LIMIT"] = "0") do={ :put "IKEv2 speed limit: off  (\$trafx ikev2 speed on)" } else={ :put "IKEv2 speed limit: on, panel's speed per user  (\$trafx ikev2 speed off)" }
    } else={ :put "IKEv2: off  (\$trafx ikev2 apply <host> [email])" }
    :if (!$oc) do={
      :if ($nLoc > 0) do={ :put ("OpenConnect: off, its settings and " . $nLoc . " locations are kept  (\$trafx oc apply)") } else={ :put "OpenConnect: off  (\$trafx oc apply <host> <email>)" }
      :return ""
    }
    :local cert "self-signed certificate"
    :if ([:len $acmeMail] > 0 && [:len $ocHost] > 0) do={ :set cert "Let's Encrypt" }
    :local hn $pubIP
    :if ([:len $ocHost] > 0) do={ :set hn $ocHost }
    :put ("OpenConnect: " . $hn . ":" . [$envGet "OCSERV_PORT"] . "  " . $cert)
    :if ($hostMode) do={ :put "locations: by host name only (no Group menu)  (\$trafx oc mode group)" } else={ :put "locations: Group menu, host names optional  (\$trafx oc mode host)" }
    :if ([$envGet "OCSERV_SPEED_LIMIT"] = "1") do={ :put "speed limit: on, panel's speed per user  (\$trafx oc speed off)" } else={ :put "speed limit: off  (\$trafx oc speed on)" }
    :local dn [$envGet "OCSERV_DEFAULT_NAME"]
    :if ([:len $dn] = 0) do={ :set dn "Default" }
    :if ($nLoc = 0) do={ :set dn "(all users)" }
    :local warn false
    :local st [$locTable $outIP]
    :local dt [$locTable $ocPool]
    :local dtx "direct"
    :if ([:len $dt] > 0) do={
      :set dtx ($dt . "  DOWN")
      :if ([$isUp $dt]) do={ :set dtx ($dt . "  up") }
    }
    :if ([:len $ocExitEnv] = 0) do={
      :put ("  " . $dn . "  exit " . $dtx . "  pool " . $ocPool . "  (as SOCKS5; own exit: \$trafx oc exit <table|none>)")
      :if ($dt != $st) do={
        :local sx $st
        :if ([:len $sx] = 0) do={ :set sx "direct" }
        :local kx $dt
        :if ([:len $kx] = 0) do={ :set kx "none" }
        :put ("  WARNING: " . $dn . " should go out like SOCKS5 (" . $sx . "); keep its exit: \$trafx oc exit " . $kx . ", or follow SOCKS5: \$trafx oc exit socks")
        :set warn true
      }
    } else={
      :put ("  " . $dn . "  exit " . $dtx . "  pool " . $ocPool . "  (own exit; as SOCKS5: \$trafx oc exit socks)")
      :local want $ocExitEnv
      :if ($want = "direct") do={ :set want "" }
      :if ($dt != $want) do={ :put ("  WARNING: " . $dn . " should go out " . $ocExitEnv . "; fix: \$trafx oc exit " . $ocExitEnv); :set warn true }
    }
    :if ($nLoc > 0) do={ :for i from=0 to=($nLoc - 1) do={
      :local p ($lPool->$i)
      :local t [$locTable $p]
      :local u "DOWN"
      :if ([:len $t] > 0 && [$isUp $t]) do={ :set u "up" }
      :local h ""
      :if ([:typeof ($vhHost->$p)] = "str") do={ :set h ("  host " . ($vhHost->$p)) }
      :put ("  " . ($lGid->$i) . "  " . ($lName->$i) . "  exit " . ($lExit->$i) . "  pool " . $p . "  " . $u . $h)
      :if ([:len $t] = 0 || [:len [/ip route find where dst-address=$p comment~"^trafx-socks"]] = 0 || [:len [/ip firewall nat find where src-address=$p comment~"^trafx-socks"]] = 0) do={
        :put ("  WARNING: rules of " . ($lGid->$i) . " are missing; fix: \$trafx location del " . ($lGid->$i) . " then add it again")
        :set warn true
      }
      :if ($hostMode && [:len $h] = 0) do={ :put ("  WARNING: " . ($lGid->$i) . " has no host name; in host mode nobody can reach it: \$trafx location host " . ($lGid->$i) . " <host>"); :set warn true }
      :if ([:len $h] > 0) do={
        :local hc [$checkHost ($vhHost->$p) $pubIP]
        :if ([:len $hc] > 0) do={ :put ("  WARNING: " . $hc . "; the certificate cannot be renewed until it is fixed"); :set warn true }
      }
    } }
    :if ($nLoc != [:len $lExit]) do={ :put "WARNING: OCSERV_LOCATIONS and TRAFX_OC_LOCATIONS do not match; run install apply again" }
    :foreach p,h in=$vhHost do={
      :local isLoc false
      :foreach q in=$lPool do={ :if ($q = $p) do={ :set isLoc true } }
      :if (!$isLoc) do={ :put ("  host " . $h . " -> pool " . $p . " (not a location: users get the Group menu)") }
    }
    :if ($nLoc < $maxLoc) do={ :put "add a location: \$trafx location add <exit> <name> [host]" }
    :return ""
  }

  # ---- location ----
  :if ($cmd = "location") do={
    :if (!$installed) do={ :error "trafx-socks is not installed: \$trafx install <panel-ip> <secret>" }
    :if (!$oc) do={ :error "locations are for OpenConnect; turn it on first: \$trafx oc apply <host> <email>" }

    :if ($sub = "add") do={
      :local vx $a3
      :local vn $a4
      :local vh $a5
      :if ([:len $vx] = 0 || [:len $vn] = 0) do={ :error "usage: \$trafx location add <exit> <name> [host]   (exit: a routing table or a tunnel interface; /routing table print)" }
      :if ([:typeof [:find $vn ":"]] != "nil" || [:typeof [:find $vn ";"]] != "nil" || [:typeof [:find $vn "="]] != "nil") do={ :error "the name may not contain : ; =" }
      :if ($nLoc >= $maxLoc) do={ :error ("at most " . $maxLoc . " locations") }
      :local g [$mkGid $vx]
      :if ([:len $g] = 0 || $g = "main") do={ :error ($vx . " gives the id \"" . $g . "\"; use another table or interface name") }
      :foreach x in=$lGid do={ :if ($x = $g) do={ :error ("location " . $g . " already exists (\$trafx location del " . $g . " first)") } }
      # the exit: a routing table, else a point-to-point tunnel interface (then a table is made for it)
      :local vt $vx
      :local vif ""
      :if ([:len [/routing table find where name=$vx]] = 0) do={
        :if ([:len [/interface find where name=$vx]] = 0) do={ :error ($vx . " is neither a routing table nor an interface (/routing table print)") }
        :set vif $vx
        :set vt ("trafx-oc-" . $g)
        :if ([:len [/routing table find where name=$vt]] > 0) do={ :error ("routing table " . $vt . " already exists") }
      }
      # pool: first free 10.21-10.39 /16 that no location, the default entry or another rule uses
      :local vp ""
      :for o from=21 to=39 do={
        :local cand ("10." . $o . ".0.0/16")
        :local used ($cand = $ocPool)
        :foreach q in=$lPool do={ :if ($q = $cand) do={ :set used true } }
        :if ([:typeof ($vhHost->$cand)] = "str") do={ :set used true }
        :if ([:len $vp] = 0 && !$used) do={
          :if ([:len [/ip route find where dst-address in $cand]] = 0 && [:len [/ip firewall mangle find where src-address=$cand]] = 0 && [:len [/ip firewall nat find where src-address=$cand]] = 0) do={ :set vp $cand }
        }
      }
      :if ([:len $vp] = 0) do={ :error "no free pool in 10.21-10.39.0.0/16" }
      :if ($hostMode && [:len $vh] = 0) do={ :error "host mode: give the location's host name: \$trafx location add <exit> <name> <host>" }
      :if ([:len $vh] > 0) do={
        :if ([:len $acmeMail] = 0) do={ :error "a host name needs the Let's Encrypt certificate: \$trafx oc apply <host> <email> first" }
        :local hc [$checkHost $vh $pubIP]
        :if ([:len $hc] > 0) do={ :error ($hc . "; nothing was changed") }
        :foreach p,h in=$vhHost do={ :if ($h = $vh) do={ :error ($vh . " is already used") } }
        :if ($vh = $ocHost) do={ :error ($vh . " is the main host name; use a sub-domain per location") }
      }
      # rules (as install.rsc)
      :if ([:len $vif] > 0) do={
        /routing table add name=$vt fib comment=$ocMark
        /ip route add dst-address=0.0.0.0/0 gateway=$vif routing-table=$vt comment=$ocMark
      }
      /ip route add dst-address=$vp gateway=$inIP comment=$ocMark
      /ip firewall nat add chain=srcnat action=masquerade src-address=$vp comment=$ocMark
      /ip firewall mangle add chain=prerouting action=mark-routing new-routing-mark=$vt passthrough=no src-address=$vp dst-address-type=!local comment=$ocMark
      [$applyDirect [$envGet "TRAFX_DIRECT"]]
      /ip firewall mangle add chain=forward action=change-mss new-mss=1280 passthrough=yes protocol=tcp tcp-flags=syn tcp-mss=1281-65535 src-address=$vp comment=$ocMark
      [$saveLocs gids=($lGid, $g) names=($lName, $vn) pools=($lPool, $vp) exits=($lExit, $vx)]
      :if ([:len [$envGet "OCSERV_DEFAULT_NAME"]] = 0) do={ [$envSet "OCSERV_DEFAULT_NAME" "Default"] }
      :if ([:len $vh] > 0) do={ [$envSet [$vhKeyOf $g] ($vh . "=" . $vp)] }
      :local u "DOWN (the tunnel has no active route yet)"
      :if ([$isUp $vt]) do={ :set u "up" }
      :put ("location " . $g . " (" . $vn . "): exit " . $vx . ", pool " . $vp . ", " . $u)
      :if ([:len $vh] > 0) do={ :put ("  host " . $vh . ": users who connect to it get " . $vn . " directly; the certificate is renewed with this name") }
      [$restart]
      :return ""
    }

    :if ($sub = "del") do={
      :if ($findLoc < 0) do={ :error "usage: \$trafx location del <id>   (ids: \$trafx list)" }
      :local i $findLoc
      :local vp ($lPool->$i)
      :local vt [$locTable $vp]
      /ip firewall mangle remove [find where src-address=$vp comment~"^trafx-socks"]
      /ip firewall nat remove [find where src-address=$vp comment~"^trafx-socks"]
      /ip route remove [find where dst-address=$vp comment~"^trafx-socks"]
      # a table made for a tunnel interface goes too
      :if ([:len $vt] > 0 && [:len [/routing table find where name=$vt comment=$ocMark]] > 0) do={
        /ip route remove [find where routing-table=$vt comment~"^trafx-socks"]
        /routing table remove [find where name=$vt comment=$ocMark]
      }
      :if ([:typeof ($vhKey->$vp)] = "str") do={ [$envSet ($vhKey->$vp) ""] }
      :local g2 [:toarray ""]
      :local n2 [:toarray ""]
      :local p2 [:toarray ""]
      :local x2 [:toarray ""]
      :for k from=0 to=($nLoc - 1) do={
        :if ($k != $i) do={
          :set g2 ($g2, ($lGid->$k))
          :set n2 ($n2, ($lName->$k))
          :set p2 ($p2, ($lPool->$k))
          :set x2 ($x2, ($lExit->$k))
        }
      }
      [$saveLocs gids=$g2 names=$n2 pools=$p2 exits=$x2]
      # "none" needs a location to be the default
      :if ([:len $g2] = 0) do={ [$envSet "OCSERV_DEFAULT_NAME" ""]; [$envSet "OCSERV_PROFILE" ""] }
      :put ("location " . ($lGid->$i) . " (" . ($lName->$i) . ") removed")
      [$restart]
      :return ""
    }

    :if ($sub = "host") do={
      :if ($findLoc < 0 || [:len $a4] = 0) do={ :error "usage: \$trafx location host <id> <host|none>" }
      :local vp ($lPool->$findLoc)
      :local k [$vhKeyOf ($lGid->$findLoc)]
      :if ([:typeof ($vhKey->$vp)] = "str") do={ :set k ($vhKey->$vp) }
      :if ($a4 = "none") do={
        :if ([:typeof ($vhKey->$vp)] != "str") do={ :put "this location has no host name"; :return "" }
        :if ($hostMode) do={ :error "host mode: a location needs its host name (\$trafx oc mode group first, or location del)" }
        [$envSet $k ""]
        :put ("host name of " . ($lGid->$findLoc) . " removed")
      } else={
        :if ([:len $acmeMail] = 0) do={ :error "a host name needs the Let's Encrypt certificate: \$trafx oc apply <host> <email> first" }
        :local hc [$checkHost $a4 $pubIP]
        :if ([:len $hc] > 0) do={ :error ($hc . "; nothing was changed") }
        :foreach p,h in=$vhHost do={ :if ($h = $a4 && $p != $vp) do={ :error ($a4 . " is already used") } }
        :if ($a4 = $ocHost) do={ :error ($a4 . " is the main host name; use a sub-domain per location") }
        [$envSet $k ($a4 . "=" . $vp)]
        :put ("host " . $a4 . " -> " . ($lName->$findLoc) . "; the certificate is renewed with this name")
      }
      [$restart]
      :return ""
    }

    :if ($sub = "default") do={
      :if ([:len $a3] = 0) do={ :error "usage: \$trafx location default <name|none>" }
      :if ([:typeof [:find $a3 ":"]] != "nil" || [:typeof [:find $a3 ";"]] != "nil") do={ :error "the name may not contain : ;" }
      :if ($nLoc = 0) do={ :error "add a location first" }
      [$envSet "OCSERV_DEFAULT_NAME" $a3]
      :put ("entry without a location: " . $a3)
      [$restart]
      :return ""
    }
    :error "usage: \$trafx location add|del|host|default ...   (\$trafx help)"
  }

  # ---- direct: destinations that skip the tunnels (e.g. Iranian sites) ----
  :if ($cmd = "direct") do={
    :if (!$installed) do={ :error "trafx-socks is not installed" }
    :if ([:len $sub] = 0) do={ :error "usage: \$trafx direct <address-list|none>   (/ip firewall address-list print count-only where list=IR)" }
    :local dl $sub
    :if ($dl = "none") do={ :set dl "" }
    :if ([:len $dl] > 0) do={
      :local dn [:len [/ip firewall address-list find where list=$dl]]
      :if ($dn = 0) do={ :error ("address list " . $dl . " not found or empty (/ip firewall address-list print count-only where list=" . $dl . ")") }
      [$envSet "TRAFX_DIRECT" $dl]
      [$applyDirect $dl]
      :put ("direct: destinations in address list " . $dl . " (" . $dn . " entries) now go out the router's own internet, not the tunnels")
    } else={
      [$envSet "TRAFX_DIRECT" ""]
      [$applyDirect ""]
      :put "direct: off, all traffic of a location goes out its tunnel"
    }
    :return ""
  }

  # ---- exit (tunnel of SOCKS5 users, and of the entry without a location unless it has its own) ----
  # "exit" sets both (the entry without a location only when it has no own exit: \$trafx oc exit);
  # "socks exit" sets SOCKS5 / HTTP / HTTPS only.
  :if ($cmd = "exit" || $cmd = "socks") do={
    :if (!$installed) do={ :error "trafx-socks is not installed" }
    :local vt $sub
    :if ($cmd = "socks" && $sub = "port") do={
      :local np [:tonum $a3]
      :if ([:typeof $np] != "num" || $np < 1 || $np > 65535) do={ :error "usage: \$trafx socks port <1-65535>   (SOCKS5 / HTTP / HTTPS port)" }
      :set np [:tostr $np]
      :local rs [/ip firewall nat find where comment=$mark and chain=dstnat and to-ports="1080"]
      :if ([:len $rs] = 0) do={ :error "the SOCKS5 port rules are missing; run \$trafx install apply" }
      :local cur [:tostr [/ip firewall nat get [:pick $rs 0] dst-port]]
      :if ($cur = $np) do={ :put ("SOCKS5 port is already " . $np); :return "" }
      :if ($np = [$envGet "OCSERV_PORT"] || $np = "80" || $np = "3799") do={ :error ("port " . $np . " is used by trafx-socks itself") }
      :foreach s in=[/ip service find where port=[:tonum $np] and !disabled] do={ :error ("router service " . [/ip service get $s name] . " uses port " . $np . "; move it first or pick another port") }
      :foreach r in=[/ip firewall nat find where chain=dstnat and dst-port=$np and !(comment~"^trafx-socks")] do={ :error ("another dst-nat rule already uses port " . $np . " (/ip firewall nat print where dst-port=" . $np . ")") }
      :foreach r in=$rs do={ /ip firewall nat set $r dst-port=$np }
      :put ("SOCKS5 / HTTP / HTTPS port: " . $np . " (was " . $cur . "); users connect to " . $pubIP . ":" . $np . "; kept after a re-install")
      :put "users with the old port in their app must change it; open the new port in any firewall in front of the router"
      :return ""
    }
    :if ($cmd = "socks" && ($sub = "on" || $sub = "off")) do={
      :if (($sub = "on") = $socksOn) do={ :put ("SOCKS5 is already " . $sub); :return "" }
      :local rs [/ip firewall nat find where comment=$mark and chain=dstnat and to-ports="1080"]
      :if ($sub = "off") do={
        :if (!$oc && !$ik) do={ :error "nothing would be left to run: turn on OpenConnect or IKEv2 first, or \$trafx uninstall" }
        [$envSet "SOCKS_ENABLED" "0"]
        # HTTP and HTTPS are on the same port; remembered for "socks on"
        [$envSet "TRAFX_HTTP" [$envGet "HTTP_ENABLED"]]
        [$envSet "TRAFX_HTTPS" [$envGet "HTTPS_ENABLED"]]
        [$envSet "HTTP_ENABLED" ""]
        [$envSet "HTTPS_ENABLED" ""]
        /ip firewall nat set $rs disabled=yes
        :put "SOCKS5 / HTTP / HTTPS off; port and exit are kept for \$trafx socks on"
      } else={
        :foreach r in=$rs do={
          :local rp [/ip firewall nat get $r dst-port]
          :foreach s in=[/ip service find where port=[:tonum $rp] and !disabled and !dynamic] do={ :error ("router service " . [/ip service get $s name] . " uses port " . $rp . " now; move it first") }
          :if ([:len [/ip firewall nat find where chain=dstnat and dst-port=$rp and !disabled and !(comment~"^trafx-socks")]] > 0) do={ :error ("another dst-nat rule uses port " . $rp . " now (/ip firewall nat print where dst-port=" . $rp . ")") }
        }
        [$envSet "SOCKS_ENABLED" ""]
        [$envSet "HTTP_ENABLED" [$envGet "TRAFX_HTTP"]]
        [$envSet "HTTPS_ENABLED" [$envGet "TRAFX_HTTPS"]]
        [$envSet "TRAFX_HTTP" ""]
        [$envSet "TRAFX_HTTPS" ""]
        /ip firewall nat set $rs disabled=no
        :put "SOCKS5 on, with the port and exit it had  (\$trafx list)"
      }
      [$set80 $pubIP $inIP $certMark]
      [$restart]
      :return ""
    }
    :if ($cmd = "socks") do={
      :if ($sub != "exit") do={ :error "usage: \$trafx socks on|off  |  \$trafx socks exit <table|none>  |  \$trafx socks port <port>" }
      :set vt $a3
    }
    :if ([:len $vt] = 0) do={ :error ("usage: \$trafx " . $cmd . " <table|none>   (/routing table print)") }
    :if ($vt = "none") do={ :set vt "" }
    :if ([:len $vt] > 0 && [:len [/routing table find where name=$vt]] = 0) do={ :error ("routing table " . $vt . " not found (/routing table print)") }
    /ip firewall mangle remove [find where comment=$mark and action="mark-routing"]
    [$setExit $outIP $vt $mark]
    :local vx $vt
    :if ($vx = "") do={ :set vx "direct" }
    :put ("exit of SOCKS5 / HTTP / HTTPS: " . $vx)
    :if ($oc) do={
      :local dn [$envGet "OCSERV_DEFAULT_NAME"]
      :if ([:len $dn] = 0) do={ :set dn "the entry without a location" }
      :if ($cmd = "exit" && [:len $ocExitEnv] = 0) do={
        [$setExit $ocPool $vt $ocMark]
        :put ("exit of " . $dn . " (OpenConnect, pool " . $ocPool . "): " . $vx)
      } else={
        :local ox [$locTable $ocPool]
        :if ([:len $ox] = 0) do={ :set ox "direct" }
        # it keeps its exit from now on, also after a re-install
        :if ([:len $ocExitEnv] = 0) do={ [$envSet "TRAFX_OC_EXIT" $ox] }
        :put ($dn . " (OpenConnect, pool " . $ocPool . ") keeps its own exit: " . $ox . "  (\$trafx oc exit <table|none|socks>)")
      }
    }
    [$applyDirect [$envGet "TRAFX_DIRECT"]]
    # with a tunnel the program asks public DNS (the router's DNS may answer with local addresses)
    :local dnsWant ""
    :if ([:len $vt] > 0) do={ :set dnsWant "1.1.1.1:53,8.8.8.8:53" }
    :local dnsHave [$envGet "DNS"]
    :if ($dnsHave != $dnsWant) do={ [$envSet "DNS" $dnsWant]; [$restart] }
    :return ""
  }

  # ---- http / https ----
  :if ($cmd = "http" || $cmd = "https") do={
    :if (!$installed) do={ :error "trafx-socks is not installed" }
    :if ($sub != "on" && $sub != "off") do={ :error "usage: \$trafx http on|off  |  \$trafx https on [host] [email]  |  \$trafx https off" }
    :if (!$socksOn) do={ :error "HTTP and HTTPS are on the SOCKS5 port, which is off: \$trafx socks on" }
    :local k "HTTP_ENABLED"
    :local v ""
    :if ($sub = "on") do={ :set v "1" }
    :local same true
    :if ($cmd = "https") do={
      :set k "HTTPS_ENABLED"
      :if ($sub = "on") do={
        :local vh $a3
        :local vm $a4
        :if ([:len $vh] = 0) do={ :set vh [$envGet "HTTPS_HOST"] }
        :if ([:len $vh] = 0) do={ :set vh $ocHost }
        :if ([:len $vm] = 0) do={ :set vm $acmeMail }
        :if ([:len $vh] = 0 || [:len $vm] = 0) do={ :error "HTTPS needs a host name and an email for its Let's Encrypt certificate: \$trafx https on <host> <email>" }
        :if ([$badMail $vm]) do={ :error ("bad email " . $vm) }
        :local hc [$checkHost $vh $pubIP]
        :if ([:len $hc] = 0) do={ :set hc [$check80] }
        :if ([:len $hc] > 0) do={ :error ($hc . "; nothing was changed") }
        :local hv $vh
        :if ($oc && $vh = $ocHost) do={ :set hv "" }
        :if ([$envGet "HTTPS_HOST"] != $hv) do={ :set same false }
        [$envSet "HTTPS_HOST" $hv]
        :if ([:len $acmeMail] = 0 && !$sep) do={ [$envSet "ACME_SEPARATE" "1"] }
        [$envSet "ACME_EMAIL" $vm]
      }
    }
    :if ($same && [$envGet $k] = $v) do={ :put ($cmd . " is already " . $sub); :return "" }
    [$envSet $k $v]
    :put ($cmd . " proxy " . $sub)
    # SOCKS5 alone has the small image, without Let's Encrypt
    :if ($cmd = "https" && $sub = "on" && !$full) do={ [$runFile ($repo . "/install.rsc") "trafx-socks-install.rsc"]; :return "" }
    [$set80 $pubIP $inIP $certMark]
    [$restart]
    :return ""
  }

  # ---- cert: one certificate for all host names, or one for each ----
  :if ($cmd = "cert") do={
    :if (!$installed) do={ :error "trafx-socks is not installed" }
    :if ($sub != "separate" && $sub != "shared") do={ :error "usage: \$trafx cert separate|shared" }
    :if ([:len $acmeMail] = 0) do={ :error "there is no Let's Encrypt certificate yet; a new one is separate for each host name anyway" }
    :if (($sub = "separate") = $sep) do={ :put ("certificates are already " . $sub); :return "" }
    :if ($sub = "separate") do={
      # another container that reads our certificate folder: with xui's own tool its name is known
      # (OCSERV_VHOST_XUI) and stays in the main certificate; else its name could get lost
      :if ($a3 != "force" && [:len [$envGet "OCSERV_VHOST_XUI"]] = 0) do={
        :foreach m in=[/container mounts find where src~"trafx-socks-data" and list!="MOUNT_TRAFX_SOCKS"] do={
          :error ("another container uses this certificate (mount list " . [/container mounts get $m list] . "), and only the main host name " . $ocHost . " would stay in it. If it uses that name: \$trafx cert separate force")
        }
      }
      [$envSet "ACME_SEPARATE" "1"]
      :put "a certificate for each host name; they are made one after the other after the restart, until then the old one is used"
      :if ([:len [$envGet "OCSERV_VHOST_XUI"]] > 0) do={ :put "the name of xui stays in the certificate of the main host name, as xui reads that file" }
      :put "needs image 0.7.0 or newer (an older one goes on with one certificate)"
    } else={
      [$envSet "ACME_SEPARATE" ""]
      :put "one certificate with all host names"
    }
    [$restart]
    :return ""
  }

  # ---- install / oc (install.rsc does the work) ----
  :if ($cmd = "install") do={
    :local ap ($sub = "apply")
    :local vpanel $sub
    :local vsec $a3
    :if ($ap) do={ :set vpanel $a3; :set vsec $a4 }
    :if ([:len $vpanel] = 0 && $installed) do={ :set vpanel [$envGet "RADIUS_SERVER"] }
    :if ([:len $vsec] = 0 && $installed) do={ :set vsec [$envGet "RADIUS_SECRET"] }
    :local bad false
    :local ar [/system resource get architecture-name]
    :if ($ar = "x86_64" || $ar = "arm64" || $ar = "arm") do={ :put ("OK    architecture " . $ar) } else={ :put ("WARN  architecture " . $ar . " cannot run containers (x86_64, arm64, arm)"); :set bad true }
    :local dm false
    :do { :set dm ([:tostr [/system device-mode get container]] = "true" || [:tostr [/system device-mode get container]] = "yes") } on-error={}
    :if ($dm) do={ :put "OK    containers allowed (device-mode)" } else={ :put "WARN  containers not allowed: /system device-mode update container=yes, then power off/on (CHR) or press reset"; :set bad true }
    :if ([:len [/system package find where name="container" and !disabled]] > 0) do={ :put "OK    container package" } else={ :put "WARN  the container package is disabled"; :set bad true }
    :local mem ([/system resource get total-memory] / 1048576)
    :if ($mem >= 512) do={ :put ("OK    RAM " . $mem . " MB") } else={ :put ("WARN  RAM " . $mem . " MB; 512 MB or more is needed") }
    :local rs ""
    :do { :set rs [:tostr [:resolve "ghcr.io"]] } on-error={}
    :if ([:len $rs] > 0) do={ :put "OK    ghcr.io resolves (image download)" } else={ :put "WARN  ghcr.io does not resolve: check /ip dns"; :set bad true }
    :if ([:len $vpanel] > 0) do={ :put ("OK    panel " . $vpanel) } else={ :put "WARN  no panel ip: \$trafx install <panel-ip> <secret>"; :set bad true }
    :if ([:len $vsec] >= 8) do={ :put "OK    secret" } else={ :put "WARN  the secret needs 8+ characters, the same as the NAS in the panel"; :set bad true }
    :if ($installed) do={ :put "OK    already installed: apply installs again with the same settings, locations and host names" } else={ :put "ADD   bridge br-trafx-socks (172.31.250.0/24), container trafx-socks, SOCKS5 on port 1080" }
    :if (!$ap) do={
      :if (!$bad) do={ :put "ready: \$trafx install apply <panel-ip> <secret>" }
      :return ""
    }
    :if ($bad) do={ :error "fix the WARN lines first" }
    :global tsPanel
    :global tsSecret
    :set tsPanel $vpanel
    :set tsSecret $vsec
    [$runFile ($repo . "/install.rsc") "trafx-socks-install.rsc"]
    :put "next: \$trafx list; more services: \$trafx oc apply <host> <email>, \$trafx ikev2 apply <host> <email>"
    :return ""
  }

  :if ($cmd = "oc") do={
    :if (!$installed) do={ :error "install first: \$trafx install apply <panel-ip> <secret>" }
    :if ($sub = "mode") do={
      :if ($a3 != "group" && $a3 != "host") do={ :error "usage: \$trafx oc mode group|host" }
      :if (!$oc) do={ :error "OpenConnect is off: \$trafx oc apply <host> <email> [group|host]" }
      :if (($a3 = "host") = $hostMode) do={ :put ("mode is already " . $a3); :return "" }
      :if ($a3 = "host") do={
        :if ([:len $acmeMail] = 0) do={ :error "host mode needs the Let's Encrypt certificate: \$trafx oc apply <host> <email> first" }
        :local miss ""
        :if ($nLoc > 0) do={ :for i from=0 to=($nLoc - 1) do={ :if ([:typeof ($vhHost->($lPool->$i))] != "str") do={ :set miss ($miss . " " . ($lGid->$i)) } } }
        :if ([:len $miss] > 0) do={ :error ("give these locations a host name first (\$trafx location host <id> <host>):" . $miss) }
        [$envSet "OCSERV_LOCATION_MODE" "host"]
        :put "mode host: no Group menu; each location by its own host name, the main host name is the entry without a location"
      } else={
        [$envSet "OCSERV_LOCATION_MODE" ""]
        :put "mode group: locations in the Group menu; locations with a host name are also reached directly by it"
      }
      [$restart]
      :return ""
    }
    :if ($sub = "speed") do={
      :if ($a3 != "on" && $a3 != "off") do={ :error "usage: \$trafx oc speed on|off" }
      :if (!$oc) do={ :error "OpenConnect is off: \$trafx oc apply <host> <email> [group|host]" }
      :local cur ([$envGet "OCSERV_SPEED_LIMIT"] = "1")
      :if (($a3 = "on") = $cur) do={ :put ("speed limit is already " . $a3); :return "" }
      :if ($a3 = "on") do={
        [$envSet "OCSERV_SPEED_LIMIT" "1"]
        :put "speed limit on: each user gets the panel's speed (Mikrotik-Rate-Limit); a speed change disconnects the user once"
      } else={
        [$envSet "OCSERV_SPEED_LIMIT" ""]
        :put "speed limit off: OpenConnect users have no speed limit"
      }
      [$restart]
      :return ""
    }
    :if ($sub = "exit") do={
      :if (!$oc) do={ :error "OpenConnect is off: \$trafx oc apply <host> <email> [group|host]" }
      :if ([:len $a3] = 0) do={ :error "usage: \$trafx oc exit <table|none|socks>   (exit of the entry without a location; socks = the same as SOCKS5)" }
      :local dn [$envGet "OCSERV_DEFAULT_NAME"]
      :if ([:len $dn] = 0) do={ :set dn "the entry without a location" }
      :local vt $a3
      :if ($a3 = "socks") do={
        :set vt [$locTable $outIP]
        [$envSet "TRAFX_OC_EXIT" ""]
      } else={
        :if ($vt = "none" || $vt = "direct") do={ :set vt "" }
        :if ([:len $vt] > 0 && [:len [/routing table find where name=$vt]] = 0) do={ :error ("routing table " . $vt . " not found (/routing table print)") }
        :local ev $vt
        :if ([:len $ev] = 0) do={ :set ev "direct" }
        [$envSet "TRAFX_OC_EXIT" $ev]
      }
      [$setExit $ocPool $vt $ocMark]
      [$applyDirect [$envGet "TRAFX_DIRECT"]]
      :local vx $vt
      :if ([:len $vx] = 0) do={ :set vx "direct" }
      :if ($a3 = "socks") do={ :set vx ($vx . " (as SOCKS5)") }
      :put ("exit of " . $dn . " (OpenConnect, pool " . $ocPool . "): " . $vx . "; kept after a re-install")
      :return ""
    }
    :if ($sub = "off") do={
      :if (!$oc) do={ :put "OpenConnect is already off"; :return "" }
      :if (!$socksOn && !$ik) do={ :error "nothing would be left to run: \$trafx socks on or \$trafx ikev2 apply first, or \$trafx uninstall" }
      # the port 80 rule is ours in common; set80 below removes it when nobody needs it
      /ip firewall nat set [find where comment=$ocMark and dst-port="80"] comment=$certMark
      /ip firewall mangle remove [find where comment=$ocMark]
      /ip firewall nat remove [find where comment=$ocMark]
      /ip route remove [find where comment=$ocMark]
      /routing table remove [find where comment=$ocMark]
      # the HTTPS proxy goes on with the host name it had
      :if ($httpsOn && [:len [$envGet "HTTPS_HOST"]] = 0) do={ [$envSet "HTTPS_HOST" $ocHost] }
      [$envSet "OCSERV_ENABLED" "0"]
      [$set80 $pubIP $inIP $certMark]
      :put "OpenConnect off; its settings, locations and host names are kept: \$trafx oc apply turns it on again"
      [$restart]
      :return ""
    }
    :if ($sub != "apply") do={ :error "usage: \$trafx oc apply|off|exit|mode|speed ...   (\$trafx help)" }
    :if ([:len $a5] > 0 && $a5 != "group" && $a5 != "host") do={ :error "the mode is group or host" }
    :if ($a5 = "host" && [:len $a3] = 0) do={ :error "host mode needs a host name and an email" }
    :if ([:len $a3] > 0 && [:len $a4] = 0) do={ :error "Let's Encrypt needs an email: \$trafx oc apply <host> <email>" }
    :if ([:len $a3] > 0) do={
      :local hc [$checkHost $a3 $pubIP]
      :if ([:len $hc] > 0) do={ :error ($hc . "; nothing was changed") }
    }
    :global tsOcserv
    :global tsOcHost
    :global tsOcEmail
    :set tsOcserv "yes"
    :set tsOcHost $a3
    :set tsOcEmail $a4
    :global tsOcMode
    :set tsOcMode $a5
    [$runFile ($repo . "/install.rsc") "trafx-socks-install.rsc"]
    :put "next: \$trafx location add <exit> <name> [host]"
    :return ""
  }

  # ---- ikev2 (rules as install.rsc, which keeps these settings) ----
  :if ($cmd = "ikev2") do={
    :if (!$installed) do={ :error "install first: \$trafx install apply <panel-ip> <secret>" }
    :if ($sub = "off") do={
      :if (!$ik) do={ :put "IKEv2 is already off"; :return "" }
      :if (!$socksOn && !$oc) do={ :error "nothing would be left to run: \$trafx socks on or \$trafx oc apply first, or \$trafx uninstall" }
      /ip firewall mangle remove [find where comment=$ikMark]
      /ip firewall nat remove [find where comment=$ikMark]
      /ip route remove [find where comment=$ikMark]
      # the host name stays: without it the certificate would be asked for again
      [$envSet "IKEV2_ENABLED" ""]
      [$set80 $pubIP $inIP $certMark]
      :put "IKEv2 off; \$trafx ikev2 apply turns it on again"
      [$restart]
      :return ""
    }
    :if ($sub = "exit") do={
      :if (!$ik) do={ :error "IKEv2 is off: \$trafx ikev2 apply <host>" }
      :if ([:len $a3] = 0) do={ :error "usage: \$trafx ikev2 exit <table|none>   (/routing table print)" }
      :local vt $a3
      :if ($vt = "none" || $vt = "direct") do={ :set vt "" }
      :if ([:len $vt] > 0 && [:len [/routing table find where name=$vt]] = 0) do={ :error ("routing table " . $vt . " not found (/routing table print)") }
      :local vx $vt
      :if ([:len $vx] = 0) do={ :set vx "direct" }
      [$envSet "TRAFX_IKEV2_EXIT" $vx]
      [$setExit $ikPool $vt $ikMark]
      [$applyDirect [$envGet "TRAFX_DIRECT"]]
      :put ("exit of IKEv2 (pool " . $ikPool . "): " . $vx . "; kept after a re-install")
      :return ""
    }
    :if ($sub = "speed") do={
      :if ($a3 != "on" && $a3 != "off") do={ :error "usage: \$trafx ikev2 speed on|off" }
      :if (!$ik) do={ :error "IKEv2 is off: \$trafx ikev2 apply <host>" }
      :local cur ([$envGet "IKEV2_SPEED_LIMIT"] != "0")
      :if (($a3 = "on") = $cur) do={ :put ("IKEv2 speed limit is already " . $a3); :return "" }
      :if ($a3 = "on") do={
        [$envSet "IKEV2_SPEED_LIMIT" ""]
        :put "IKEv2 speed limit on: each user gets the panel's speed (Mikrotik-Rate-Limit); a change in the panel works at once"
      } else={
        [$envSet "IKEV2_SPEED_LIMIT" "0"]
        :put "IKEv2 speed limit off: IKEv2 users have no speed limit"
      }
      [$restart]
      :return ""
    }
    :if ($sub != "apply") do={ :error "usage: \$trafx ikev2 apply <host> [email] | exit <table|none> | speed on|off | off" }
    :local vh $a3
    :if ([:len $vh] = 0) do={ :set vh [$envGet "IKEV2_HOST"] }
    :if ([:len $vh] = 0) do={ :error "usage: \$trafx ikev2 apply <host> [email]   (e.g. ike.example.com, an A record to this router; may be the OpenConnect host too)" }
    :local vm $a4
    :if ([:len $vm] = 0) do={ :set vm $acmeMail }
    :if ([:len $vm] = 0) do={ :error "IKEv2 clients check the certificate; Let's Encrypt needs an email: \$trafx ikev2 apply <host> <email>" }
    :if ([$badMail $vm]) do={ :error ("bad email " . $vm) }
    # UDP 500 / 4500 can serve one IPsec only: the router's own or this one
    :local l2 "no"
    :do { :if ([/interface l2tp-server server get enabled]) do={ :set l2 [:tostr [/interface l2tp-server server get use-ipsec]] } } on-error={}
    :if ($l2 != "no" && $l2 != "false") do={ :error "the router's L2TP server uses IPsec (/interface l2tp-server server print); both cannot run. Nothing was changed" }
    :if ([:len [/ip ipsec peer find where !disabled]] > 0) do={ :error "the router's own IPsec / IKEv2 is in use (/ip ipsec peer print); both cannot run. Nothing was changed" }
    :foreach r in=[/ip firewall nat find where chain=dstnat and !disabled and dst-port~"(^|,)(500|4500)(,|\$)" and !(comment~"^trafx-socks")] do={ :error "UDP 500 / 4500 is already forwarded by another NAT rule (/ip firewall nat print where chain=dstnat). Nothing was changed" }
    :local hc [$checkHost $vh $pubIP]
    :if ([:len $hc] = 0) do={ :set hc [$check80] }
    :if ([:len $hc] > 0) do={ :error ($hc . "; nothing was changed") }
    :if ([:len $ikPool] = 0) do={
      :for o from=40 to=59 do={
        :local cand ("10." . $o . ".0.0/16")
        :if ([:len $ikPool] = 0 && $cand != $ocPool) do={
          :if ([:len [/ip route find where dst-address in $cand]] = 0 && [:len [/ip firewall mangle find where src-address=$cand]] = 0 && [:len [/ip firewall nat find where src-address=$cand]] = 0) do={ :set ikPool $cand }
        }
      }
      :if ([:len $ikPool] = 0) do={ :error "no free pool in 10.40-10.59.0.0/16" }
    }
    # exit: what it had, else as the entry without a location, else as SOCKS5
    :local vx [$envGet "TRAFX_IKEV2_EXIT"]
    :if ([:len $vx] = 0) do={ :if ($oc) do={ :set vx [$locTable $ocPool] } else={ :set vx [$locTable $outIP] } }
    :if ([:len $vx] = 0) do={ :set vx "direct" }
    :local vt $vx
    :if ($vt = "direct") do={ :set vt "" }
    :if ([:len $vt] > 0 && [:len [/routing table find where name=$vt]] = 0) do={ :error ("routing table " . $vt . " (exit of IKEv2) not found; nothing was changed") }
    [$envSet "IKEV2_ENABLED" "1"]
    [$envSet "IKEV2_HOST" $vh]
    [$envSet "IKEV2_POOL" $ikPool]
    [$envSet "IKEV2_NAT" "0"]
    # strongSwan encrypts itself: with the IPsec of RouterOS's kernel users connect but get no traffic
    [$envSet "IKEV2_IPSEC" "user"]
    [$envSet "TRAFX_IKEV2_EXIT" $vx]
    :put ("IKEv2: server and remote ID " . $vh . ", panel user name and password; pool " . $ikPool . ", exit " . $vx)
    :if ([:len $acmeMail] = 0 && !$sep) do={ [$envSet "ACME_SEPARATE" "1"] }
    [$envSet "ACME_EMAIL" $vm]
    # SOCKS5 alone has the small image: install.rsc puts the full one and makes the rules
    :if (!$full) do={ [$runFile ($repo . "/install.rsc") "trafx-socks-install.rsc"]; :return "" }
    /ip firewall mangle remove [find where comment=$ikMark]
    /ip firewall nat remove [find where comment=$ikMark]
    /ip route remove [find where comment=$ikMark]
    /ip route add dst-address=$ikPool gateway=$inIP comment=$ikMark
    /ip firewall nat add chain=dstnat action=dst-nat protocol=udp dst-address=$pubIP dst-port=500 to-addresses=$inIP to-ports=500 comment=$ikMark
    /ip firewall nat add chain=dstnat action=dst-nat protocol=udp dst-address=$pubIP dst-port=4500 to-addresses=$inIP to-ports=4500 comment=$ikMark
    /ip firewall nat add chain=srcnat action=masquerade src-address=$ikPool comment=$ikMark
    [$setExit $ikPool $vt $ikMark]
    /ip firewall mangle add chain=forward action=change-mss new-mss=1280 passthrough=yes protocol=tcp tcp-flags=syn tcp-mss=1281-65535 src-address=$ikPool comment=$ikMark
    /ip firewall mangle add chain=forward action=change-mss new-mss=1280 passthrough=yes protocol=tcp tcp-flags=syn tcp-mss=1281-65535 dst-address=$ikPool comment=$ikMark
    [$applyDirect [$envGet "TRAFX_DIRECT"]]
    [$set80 $pubIP $inIP $certMark]
    :put "needs image 0.7.0 or newer; if the program was installed before that: \$trafx update"
    [$restart]
    :return ""
  }

  :if ($cmd = "update") do={
    :if (!$installed) do={ :error "trafx-socks is not installed" }
    :global tsImage
    :set tsImage $sub
    [$runFile ($repo . "/update.rsc") "trafx-socks-update.rsc"]
    :put "to update this tool too: /tool fetch and /import of trafx.rsc again"
    :return ""
  }

  :if ($cmd = "uninstall") do={
    :put ("container: " . [:len [/container find where name=$ctName]] . ", NAT: " . [:len [/ip firewall nat find where comment~"^trafx-socks"]] . ", mangle: " . [:len [/ip firewall mangle find where comment~"^trafx-socks"]] . ", routes: " . [:len [/ip route find where comment~"^trafx-socks"]] . ", tables: " . [:len [/routing table find where comment~"^trafx-socks"]] . ", envs: " . [:len [/container envs find where list=$envList]])
    :if ($sub != "apply") do={ :put "these are removed by: \$trafx uninstall apply   (back up first: /export file=before-trafx-uninstall)"; :return "" }
    [$runFile ($repo . "/uninstall.rsc") "trafx-socks-uninstall.rsc"]
    :put "the tool itself stays; to remove it too: /system scheduler remove [find where name=trafx-load]"
    :return ""
  }

  :error ("unknown command " . $cmd . ": \$trafx help")
}
:put "trafx loaded. In the terminal: :global trafx; \$trafx help"
