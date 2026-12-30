# Two independent tests, so that they can run at the same time.
{ pkgs, testers }:
let
  inherit (pkgs) lib;
  interface = v4: v6: {
    ipv4.addresses = lib.mkForce (
      map (address: {
        inherit address;
        prefixLength = 24;
      }) v4
    );
    # A global prefix, as routers assign it in the LAN.
    ipv6.addresses = lib.mkForce [
      {
        address = v6;
        prefixLength = 64;
      }
    ];
  };

  user = {
    virtualisation = {
      memorySize = 2048;
      writableStore = true;
    };
    users.users.alice.isNormalUser = true;
    environment.systemPackages = [
      pkgs.agent-sandbox
      pkgs.pi-sandbox
      pkgs.curl
      pkgs.direnv
      pkgs.git
    ];
  };
  helpers = ''
    import shlex

    def alice(command):
        return f"su - alice -c {shlex.quote('cd project && ' + command)}"

  '';
in
{
  # Runs verify.sh.
  isolation = testers.runNixOSTest {
    name = "agent-sandbox-isolation";
    nodes.machine = user;
    testScript = helpers + ''
      machine.wait_for_unit("multi-user.target")
      machine.succeed("su - alice -c 'git init -q project'")
      with subtest("Isolation"):
          machine.succeed("su - alice -c 'git config --global user.name A; git config --global user.email a@example.org'")
          status, output = machine.execute("su - alice -c 'bash ${./verify.sh}' 2>&1")
          print(output)
          assert status == 0
          machine.succeed(alice("pi-sandbox --version"))
    '';
  };

  no-ipv6 = testers.runNixOSTest {
    name = "agent-sandbox-no-ipv6";
    nodes.machine = {
      imports = [ user ];
      boot.kernelParams = [ "ipv6.disable=1" ];
    };
    testScript = helpers + ''
      machine.wait_for_unit("multi-user.target")
      machine.succeed("su - alice -c 'mkdir project'")
      machine.succeed(alice("agent-sandbox -- true"))
    '';
  };

  # The server is in the LAN and on the Internet.
  network = testers.runNixOSTest {
    name = "agent-sandbox-network";
    nodes.server = {
      networking.firewall.enable = false;
      networking.interfaces.eth1 = interface [ "192.168.1.2" "203.0.113.2" ] "2001:db8:1::2";
      services.nginx = {
        enable = true;
        virtualHosts.default = {
          default = true;
          locations."/".return = "200 ok";
        };
      };
      services.dnsmasq = {
        enable = true;
        settings.address = "/internet.test/203.0.113.2";
      };
    };

    nodes.machine = {
      imports = [ user ];
      networking = {
        interfaces.eth1 = interface [ "192.168.1.1" ] "2001:db8:1::1";
        defaultGateway = {
          address = "192.168.1.2";
          interface = "eth1";
        };
        nameservers = [ "192.168.1.2" ];
      };
      # Its stub on the loopback of the host is out of reach.
      services.resolved.enable = true;
      systemd.services.local = {
        wantedBy = [ "multi-user.target" ];
        script = "${lib.getExe pkgs.python3} -m http.server 8000";
      };
    };

    testScript = helpers + ''
      def curl(url, options=""):
          return alice(f"agent-sandbox {options} -- curl -sS --max-time 5 {shlex.quote(url)} >&2")

      start_all()
      server.wait_for_unit("nginx.service")
      server.wait_for_unit("dnsmasq.service")
      machine.wait_for_unit("multi-user.target")
      machine.wait_for_open_port(8000)
      machine.succeed("su - alice -c 'git init -q project'")

      with subtest("Internet"):
          machine.succeed(curl("http://internet.test"))

      with subtest("LAN and host"):
          for url in ["http://192.168.1.2", "http://[2001:db8:1::2]"]:
              # The check needs a reachable server.
              machine.succeed(f"curl -sS --max-time 5 '{url}'")
              machine.fail(curl(url))
          for host in ["127.0.0.1", "192.168.1.1", "[2001:db8:1::1]"]:
              machine.fail(curl(f"http://{host}:8000"))
          machine.fail(alice("agent-sandbox -- ${lib.getExe' pkgs.iproute2 "ip"} rule del pref 20"))

      with subtest("Options for the network"):
          machine.succeed(curl("http://192.168.1.2", "--allow-net 192.168.1.2"))
          machine.succeed(curl("http://[2001:db8:1::2]", "--allow-net 2001:db8:1::2"))
          machine.fail(curl("http://192.168.1.2", "--allow-net 192.168.1.3"))
          machine.succeed(curl("http://127.0.0.1:8000", "--host-net"))

      with subtest("Forwarded ports survive Ctrl+C"):
          machine.succeed(
              "systemd-run --unit forward --uid alice --working-directory /home/alice/project "
              "-E HOME=/home/alice -E PATH=\"$PATH\" "
              "agent-sandbox --forward 3000 -- python3 ${./test-server.py}"
          )
          machine.wait_until_succeeds("curl -sS --max-time 5 http://127.0.0.1:3000", timeout=10)
          machine.fail("curl -sS --max-time 5 http://192.168.1.1:3000")
          machine.succeed("kill -INT -- -$(systemctl show -P MainPID forward)")
          machine.wait_until_succeeds("journalctl -u forward | grep interrupted", timeout=10)
          machine.succeed("curl -sS --max-time 5 http://127.0.0.1:3000")
    '';
  };
}
