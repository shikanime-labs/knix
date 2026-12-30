---
name: knix-change
description: Use when changing anything in this repo - an option, an RKE2 setting, the firewall, kernel settings, or the Flux, Longhorn, Multus and CoreDNS addons.
version: 0.1.0
author: Automata
license: Apache-2.0
platforms: [linux, macos]
metadata:
  hermes:
    tags: [nixos, rke2, kubernetes, longhorn, knix]
---

# Change Knix Safely

Knix is a NixOS module that runs RKE2. It configures the control plane and the
network of real clusters, so a mistake here can cut off every node. A merge
here reaches no machine by itself: the `machines` repository has to raise its
`knix` input first.

## Where things are

| Concern | File |
| --- | --- |
| General options under `services.knix` | `modules/knix.nix` |
| RKE2 flags, kernel settings, firewall | `modules/rke2.nix` |
| Pod network | `modules/canal.nix`, `modules/multus.nix` |
| Cluster DNS | `modules/coredns.nix` |
| Flux operator and instance | `modules/flux.nix` |
| Longhorn and what it needs on the host | `modules/longhorn.nix` |
| Prometheus resource definitions | `modules/prometheus.nix` |

One concern per file. A new one gets its own file, plus a line in
`modules/default.nix`.

## Does it belong here

- True for any RKE2 cluster: here.
- True for one cluster or machine: in `machines`, through an option.
- An app or anything that Flux can apply: in `manifests`.
- Before you add an option, check that `extraConfig` can't already do it.

## Steps

1. Read the module and search who sets the option in `machines`:
   `gh api -X GET search/code -f q='<option> repo:shikanime-labs/machines'`.

2. Edit. Keep the option names that `machines` uses. When a name has to
   change, prepare the `machines` PR too, and say which one merges first.

3. `nix fmt`, then `nix flake check --accept-flake-config --no-pure-eval`.

4. Test the change in a real configuration. The check above does not evaluate
   the modules on a host. From a clone of `machines`:

   ```bash
   nix eval --raw --accept-flake-config --no-pure-eval \
     --override-input knix path:/path/to/knix \
     .#nixosConfigurations.<host>.config.system.build.toplevel.drvPath
   ```

   Do it for one server and one agent. For a refactor, the path must be the
   same as without the override.

5. For a script or a service, also run it in a NixOS test machine
   (`pkgs.testers.runNixOSTest`) when you can. Say when you could not.

6. In the PR, write what restarts on a node, and whether nodes must go one by
   one.

7. After the merge, open the PR that raises the input in `machines`:
   `nix flake update knix`. Its rollout is described in the skill
   `fleet-rollout` there.

## Rules

- Scripts with real logic are Rust, inline, with `pkgs.writers.writeRustBin`
  and its defaults.
- Never lower a NixOS default, such as `vm.max_map_count`. Compare first.
- `extraConfig` values are merged over the defaults, and a list replaces the
  whole default list. Repeat the entries you want to keep.
- Agents do not get static manifests, charts or an audit policy. Only servers
  do.
- Kubernetes data in Nix goes through `pkgs.formats` or `builtins.toJSON`,
  never through hand-written YAML text.

## Pitfalls

- Outgoing IPv6 to global addresses is rejected on the cluster interface,
  except for DNS and neighbour discovery. A new exception goes before the
  reject rule. Programs that try IPv6 first look slow because of this rule.
- Rules added with `extraCommands` need their matching removal in
  `extraStopCommands`, or they stay active after the firewall stops.
- Ports 30000 to 32767 are kept for NodePorts.
- RKE2 applies the files in its manifests folder again at each start of
  `rke2-server`. A change made by hand in the cluster to one of these objects
  is lost then.
- Removing a manifest from Nix does not delete the object from the cluster.
- Longhorn runs programs of the host. A path it uses must exist on the node,
  in the place it looks for it.
- Chart versions come with a hash. Change both.

## Ask first

A new RKE2 release or channel, a change of pod or service address ranges, the
etcd settings, a firewall rule that opens a port, or turning an addon off.
Address ranges can't be changed on a running cluster.

## Verification

`nix fmt` changes nothing more, the check passes, and one server and one agent
of `machines` evaluate with this version.
