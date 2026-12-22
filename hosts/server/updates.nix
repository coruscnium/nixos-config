# `laptop-update <name>` (also reachable from the desktop as `laptop <name>`):
# pull the latest git commit for a hosted app, sync its working tree to the
# served directory, and restart its systemd service if anything changed.
# Add new hosted repositories to `apps` below.
{ lib, pkgs, ... }:

let
  apps = {
    site = {
      repo = "git@github.com:coruscnium/coruscnium-me.git";
      branch = "main";
      checkout = "/srv/coruscnium-site-repo";
      serve = "/srv/coruscnium-site";
      service = "coruscnium-site";
    };
  };

  cases = lib.concatStringsSep "\n" (
    lib.mapAttrsToList (name: app: ''
      ${name})
        repo="${app.repo}"
        branch="${app.branch}"
        checkout="${app.checkout}"
        serve="${app.serve}"
        service="${app.service}"
        ;;
    '') apps
  );

  known = lib.concatStringsSep ", " (lib.attrNames apps);
in
{
  systemd.tmpfiles.rules = [
    "d /srv/coruscnium-site-repo 0755 coru users -"
  ];

  environment.systemPackages = [
    (pkgs.writeShellApplication {
      name = "laptop-update";
      runtimeInputs = [
        pkgs.gitMinimal
        pkgs.rsync
        pkgs.coreutils
        pkgs.openssh
      ];
      text = ''
        set -euo pipefail
        unset LD_LIBRARY_PATH
        export PATH="/run/wrappers/bin:/run/current-system/sw/bin:$PATH"
        export GIT_SSH_COMMAND="ssh -i $HOME/.ssh/coruscnium-site-deploy -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=yes"

        if [[ $# -ne 1 || "$1" == "-h" || "$1" == "--help" ]]; then
          echo "usage: laptop-update <${known}>" >&2
          exit 2
        fi

        case "$1" in
        ${cases}
          *)
            echo "laptop-update: unknown target '$1' (known: ${known})" >&2
            exit 2
            ;;
        esac

        if [[ ! -d "$checkout/.git" ]]; then
          if [[ -d "$checkout" ]] && [[ -n "$(ls -A "$checkout")" ]]; then
            echo "$1: $checkout exists but is not an empty git clone" >&2
            exit 1
          fi
          mkdir -p "$checkout"
          git clone --quiet --branch "$branch" "$repo" "$checkout"
          echo "$1: cloned $repo"
          first=1
        else
          first=0
        fi

        before=$(git -C "$checkout" rev-parse HEAD)
        git -C "$checkout" fetch --quiet origin "$branch"
        git -C "$checkout" checkout --quiet "$branch"
        if ! git -C "$checkout" merge --ff-only --quiet "origin/$branch"; then
          echo "$1: cannot fast-forward $checkout to origin/$branch (local changes?)" >&2
          exit 1
        fi
        after=$(git -C "$checkout" rev-parse HEAD)

        rsync -a --delete --exclude .git "$checkout/" "$serve/"

        if [[ "$first" == 1 || "$before" != "$after" ]]; then
          if [[ "$first" == 0 ]]; then
            echo "$1: updated $(git -C "$checkout" rev-list --count "$before..$after") commit(s) to $(git -C "$checkout" rev-parse --short "$after")"
            git -C "$checkout" log --oneline "$before..$after" | sed 's/^/  /'
          else
            echo "$1: cloned at $(git -C "$checkout" rev-parse --short "$after")"
          fi
          sudo systemctl restart "$service"
          echo "$1: restarted $service"
        else
          echo "$1: already up to date ($(git -C "$checkout" rev-parse --short "$after"))"
        fi
      '';
    })
  ];
}
