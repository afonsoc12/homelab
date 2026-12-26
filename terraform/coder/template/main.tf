# Coder workspace template "ai-dev": one workspace per GitHub repository.
# A workspace is one Deployment (non-root) plus a home volume in the devops namespace. It clones the
# repository, installs Claude Code and a few pinned tools, runs code-server, and keeps Claude Code
# Remote Control running so a Claude app session can drive it.
#
# One-time per workspace, in its terminal: `claude auth login`, then `claude remote-control` once to
# answer its "Enable Remote Control?" question. After that the supervisor below keeps it running.
terraform {
  required_providers {
    coder      = { source = "coder/coder" }
    kubernetes = { source = "hashicorp/kubernetes" }
  }
}

provider "coder" {}
provider "kubernetes" {}

variable "namespace" {
  type = string
}

# Public hostname Coder is served on; the agent is pointed at the in-cluster Service instead.
variable "coder_host" {
  type = string
}

# Where the age key is mounted in the workspace, and the email commits are made with (both from SOPS).
variable "age_key_file" {
  type      = string
  sensitive = true
}

variable "git_email" {
  type      = string
  sensitive = true
}

# The commit author and committer name: the GitHub App's bot login, so git and GitHub show the same name.
variable "git_name" {
  type      = string
  sensitive = true
}

# Comma-separated GitHub owners (a user or an organization) for the workspace's owner dropdown.
variable "owners" {
  type    = string
  default = ""
}

# Multi-repository mode: a comma-separated list of owner/repo. When set, the workspace clones all of them into
# ~/git/<label>, and the owner and repo parameters are not asked for.
# The name Claude's apps show for a multi-repository workspace's Remote Control environment (default: the workspace name).
variable "rc_name" {
  type      = string
  default   = ""
  sensitive = true
}

variable "repos" {
  type      = string
  default   = ""
  sensitive = true
}

# Whether the workspace may talk to the cluster. When true it runs as the `workspace-ops` service account,
# read-only except in the sandbox namespace (defined in the Coder values); when false no service account token is mounted at all.
variable "cluster_access" {
  type    = bool
  default = false
}

data "coder_workspace" "me" {}
data "coder_workspace_owner" "me" {}

# GitHub login for private repositories and pushing. Needs a GitHub OAuth app registered in Coder
# (CODER_EXTERNAL_AUTH_0_*); not set up yet, so public repositories only for now.
# data "coder_external_auth" "github" {
#   id       = "github"
#   optional = true
# }

locals {
  owner_list = split(",", var.owners)
}

data "coder_parameter" "owner" {
  count        = var.repos == "" ? 1 : 0
  name         = "owner"
  display_name = "GitHub owner"
  description  = "The user or organization that owns the repository"
  type         = "string"
  default      = local.owner_list[0]
  mutable      = false
  dynamic "option" {
    for_each = local.owner_list
    content {
      name  = option.value
      value = option.value
    }
  }
}

data "coder_parameter" "repo" {
  count        = var.repos == "" ? 1 : 0
  name         = "repo"
  display_name = "Repository name"
  description  = "Cloned over HTTPS from the owner above (public repositories only for now)"
  type         = "string"
  default      = "homelab"
  mutable      = false
}

data "coder_parameter" "cpu" {
  name         = "cpu"
  display_name = "CPU cores"
  type         = "number"
  default      = "2"
  mutable      = true
  option {
    name  = "2"
    value = "2"
  }
  option {
    name  = "4"
    value = "4"
  }
}

data "coder_parameter" "memory" {
  name         = "memory"
  display_name = "Memory (GiB)"
  type         = "number"
  default      = "4"
  mutable      = true
  option {
    name  = "4"
    value = "4"
  }
  option {
    name  = "8"
    value = "8"
  }
}

data "coder_parameter" "disk" {
  name         = "disk"
  display_name = "Home disk (GiB)"
  type         = "number"
  default      = "20"
  mutable      = false
  option {
    name  = "20"
    value = "20"
  }
  option {
    name  = "50"
    value = "50"
  }
}

locals {
  # Shown to the agent only in a workspace that has cluster access. Written for column 0 of the instructions file.
  cluster_note = <<-NOTE
    - `kubectl` works against the cluster as a read-only service account: you can read almost everything in every
      namespace (pods, logs, events, deployments, ArgoCD applications, certificates, `kubectl top`), delete a pod to
      restart it, run `kubectl rollout restart`, and add labels or annotations to Deployments, StatefulSets and
      DaemonSets. In `addons` you can also start a plain sync of an ArgoCD application (no pruning, no overrides):
      `kubectl -n addons patch app <name> --type merge -p '{"operation":{"initiatedBy":{"username":"workspace-ops"},"sync":{}}}'`
      (copy its `spec.syncPolicy.syncOptions` into `sync.syncOptions` if it has any).
      You cannot read Secrets, exec into pods, scale, or change what a workload runs: the API server
      rejects it. Fix problems through Git and ArgoCD, not with `kubectl edit`.
    - The `sandbox` namespace is the exception: there you can create, change, scale and delete workloads, Services,
      Ingresses, volume claims, ConfigMaps and Secrets with `kubectl` or `helm`, to try things out. Pods that need host access
      are rejected, and you still cannot exec into pods. Other apps may run there: change only what you
      created, and remove it when done.
  NOTE
  multi        = var.repos != ""
  repos_list   = local.multi ? [for r in split(",", var.repos) : trimspace(r)] : ["${data.coder_parameter.owner[0].value}/${data.coder_parameter.repo[0].value}"]
  repo_name    = local.multi ? "" : data.coder_parameter.repo[0].value
  # Where the editor and Claude Code start: the single repository, or the folder with every repository inside it.
  # In multi mode the repositories sit inside a folder named after the label (Claude's apps show the folder's name).
  label_slug = lower(replace(trimspace(nonsensitive(var.rc_name)), " ", "-"))
  # Everything lives in ~/git/<owner>/<repo>: the GitHub owner for a single repository, the label (without hyphens) for a
  # set of repositories.
  owner_dir = local.multi ? (local.label_slug != "" ? replace(local.label_slug, "-", "") : lower(data.coder_workspace.me.name)) : data.coder_parameter.owner[0].value
  root_dir  = "/home/coder/git/${local.owner_dir}"
  workdir   = local.multi ? local.root_dir : "${local.root_dir}/${local.repo_name}"
  # Earlier layouts, moved into place at start.
  old_roots = join(" ", compact(["/home/coder/work", local.multi && local.label_slug != "" ? "/home/coder/${local.label_slug}" : ""]))
  # The name Claude's apps show for this workspace's Remote Control environment.
  rc_name = local.multi ? (local.label_slug != "" ? local.label_slug : lower(data.coder_workspace.me.name)) : local.repo_name
  # The pod is coder-<workspace>-<generated suffix>. The volume keeps its original name, which includes the
  # owner: renaming it would create an empty volume and drop the workspace's files.
  name     = "coder-${lower(data.coder_workspace.me.name)}"
  pvc_name = "coder-${lower(data.coder_workspace_owner.me.name)}-${lower(data.coder_workspace.me.name)}-home"
  labels = {
    "app.kubernetes.io/name"    = "coder-workspace"
    "app.kubernetes.io/part-of" = "coder-workspace"
    "coder.owner"               = lower(data.coder_workspace_owner.me.name)
    "coder.workspace"           = lower(data.coder_workspace.me.name)
  }
}

resource "coder_agent" "main" {
  os = "linux"
  # Only selects the agent bootstrap script; the pod runs on either architecture and the real binary is
  # chosen at start from the node (see the container command).
  arch = "amd64"
  dir  = "/home/coder"

  env = {
    REPOS     = join(" ", local.repos_list)
    ROOT      = local.root_dir
    OLD_ROOTS = local.old_roots
    WORKDIR   = local.workdir
    RC_NAME   = local.rc_name
    # Sessions Remote Control starts on its own are named after the label, not the hostname.
    CLAUDE_REMOTE_CONTROL_SESSION_NAME_PREFIX = local.multi ? local.rc_name : null
    # renovate: datasource=npm depName=@anthropic-ai/claude-code
    CLAUDE_VERSION      = "2.1.352"
    DISABLE_AUTOUPDATER = "1"
    GIT_AUTHOR_NAME     = var.git_name
    GIT_COMMITTER_NAME  = var.git_name
    GIT_AUTHOR_EMAIL    = var.git_email
    GIT_COMMITTER_EMAIL = var.git_email
    SOPS_AGE_KEY_FILE   = var.age_key_file
    CODE_SERVER_URL     = "https://${var.coder_host}/@${data.coder_workspace_owner.me.name}/${data.coder_workspace.me.name}.main/apps/code-server/"
  }

  startup_script_behavior = "non-blocking"
  startup_script          = <<-EOT
    set -u
    # Files created here must not be group-writable: git gtr refuses to use Git config files that are.
    umask 022
    export PATH="$HOME/.local/bin:$PATH"
    mkdir -p "$HOME/.local/bin" "$ROOT"

    grep -q '# coder workspace' ~/.bashrc 2>/dev/null || cat >> ~/.bashrc <<'RC'
    # coder workspace
    export PATH="$HOME/.local/bin:$PATH" DISABLE_AUTOUPDATER=1
    umask 022
    RC
    # Login shells (the Coder web terminal) read ~/.profile instead of ~/.bashrc; give them the same PATH.
    grep -q '# coder workspace' ~/.profile 2>/dev/null || cat >> ~/.profile <<'RC'
    # coder workspace
    [ -f "$HOME/.bashrc" ] && . "$HOME/.bashrc"
    RC

    # Pinned tools for the architecture of the node this pod landed on, each verified against the checksum
    # its project publishes for exactly this version. Renovate bumps the versions.
    # renovate: datasource=github-releases depName=kubernetes/kubernetes
    KUBECTL_VERSION=v1.38.0
    # renovate: datasource=github-releases depName=getsops/sops
    SOPS_VERSION=v3.13.3
    # renovate: datasource=github-releases depName=helm/helm
    HELM_VERSION=v4.3.3
    # renovate: datasource=github-releases depName=astral-sh/uv
    UV_VERSION=0.14.0
    case "$(uname -m)" in
      aarch64|arm64) GOARCH=arm64; UVARCH=aarch64 ;;
      *) GOARCH=amd64; UVARCH=x86_64 ;;
    esac
    W=$(mktemp -d)
    sum_of() { # checksum-url file-name: print the published sha256 of that file
      curl -fsSL --retry 3 "$1" | awk -v f="$2" 'NF==1 {print $1; exit} $2==f || $2=="*"f {print $1; exit}'
    }
    fetch() { # url checksum-url destination
      f=$(basename "$1"); s=$(sum_of "$2" "$f")
      curl -fsSL --retry 3 -o "$3" "$1" && [ -n "$s" ] && echo "$s  $3" | sha256sum -c - >/dev/null
    }
    bin() { # name url checksum-url
      fetch "$2" "$3" "$W/$1" && install -m0755 "$W/$1" "$HOME/.local/bin/$1" || echo "install of $1 failed"
    }
    tgz() { # name url checksum-url path-inside-archive...
      n=$1; u=$2; c=$3; shift 3
      fetch "$u" "$c" "$W/$n.tgz" && mkdir -p "$W/$n" && tar -xzf "$W/$n.tgz" -C "$W/$n" \
        && for p in "$@"; do install -m0755 "$W/$n/$p" "$HOME/.local/bin/$(basename "$p")"; done \
        || echo "install of $n failed"
    }
    K=https://dl.k8s.io/release/$KUBECTL_VERSION/bin/linux/$GOARCH/kubectl
    [ -x "$HOME/.local/bin/kubectl" ] || bin kubectl "$K" "$K.sha256"
    S=https://github.com/getsops/sops/releases/download/$SOPS_VERSION
    [ -x "$HOME/.local/bin/sops" ] || bin sops "$S/sops-$SOPS_VERSION.linux.$GOARCH" "$S/sops-$SOPS_VERSION.checksums.txt"
    H=https://get.helm.sh/helm-$HELM_VERSION-linux-$GOARCH.tar.gz
    [ -x "$HOME/.local/bin/helm" ] || tgz helm "$H" "$H.sha256sum" "linux-$GOARCH/helm"
    U=https://github.com/astral-sh/uv/releases/download/$UV_VERSION/uv-$UVARCH-unknown-linux-musl.tar.gz
    [ -x "$HOME/.local/bin/uv" ] || tgz uv "$U" "$U.sha256" "uv-$UVARCH-unknown-linux-musl/uv" "uv-$UVARCH-unknown-linux-musl/uvx"

    # git gtr (git worktree runner): a shell tool, installed from its pinned tag into ~/.local.
    # renovate: datasource=github-tags depName=coderabbitai/git-worktree-runner
    GTR_VERSION=v3.3.1
    if ! command -v git-gtr >/dev/null 2>&1; then
      rm -rf "$HOME/.local/share/git-worktree-runner"
      git clone -q --depth 1 --branch "$GTR_VERSION" https://github.com/coderabbitai/git-worktree-runner.git \
        "$HOME/.local/share/git-worktree-runner" \
        && ln -sf "$HOME/.local/share/git-worktree-runner/bin/git-gtr" "$HOME/.local/bin/git-gtr" \
        || echo "install of git gtr failed"
    fi

    # Python: uv downloads a managed Python on demand; install one up front so `python3` is on the PATH.
    [ -x "$HOME/.local/bin/python3" ] || { nohup uv python install 3.13 --default >"$HOME/.uv-python.log" 2>&1 & }

    # Standard network and shell tools (dig, ping, iperf3, nc, ss, jq, ...), installed without root from Debian's
    # signed repository by workspace-tools. Runs in the background so a slow mirror cannot delay the rest.
    echo '${filebase64("${path.module}/workspace-tools.sh")}' | base64 -d > "$HOME/.local/bin/workspace-tools" \
      && chmod +x "$HOME/.local/bin/workspace-tools" \
      && { nohup "$HOME/.local/bin/workspace-tools" >"$HOME/.workspace-tools.log" 2>&1 & }

    # review-diff: opens all changes of a branch as one diff in code-server.
    echo '${filebase64("${path.module}/review-diff.sh")}' | base64 -d > "$HOME/.local/bin/review-diff" \
      && chmod +x "$HOME/.local/bin/review-diff"

    [ -x "$HOME/.local/bin/claude" ] || curl -fsSL https://claude.ai/install.sh | bash -s -- "$CLAUDE_VERSION" \
      || echo "claude install failed; retry: curl -fsSL https://claude.ai/install.sh | bash -s -- $CLAUDE_VERSION"

    git config --global user.name "$GIT_AUTHOR_NAME"
    git config --global user.email "$GIT_AUTHOR_EMAIL"
    git config --global pull.ff only

    # Git talks to GitHub over SSH only, with the key Coder holds for you (GIT_SSH_COMMAND is set by the agent and
    # the key never lands on disk). The host keys come from GitHub's own published list.
    git config --global url."git@github.com:".insteadOf "https://github.com/"
    mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
    curl -fsSL --retry 3 https://api.github.com/meta | grep -oE '"ssh-[^"]+"' | tr -d '"' | sed 's/^/github.com /' \
      > "$HOME/.ssh/known_hosts.new" && [ -s "$HOME/.ssh/known_hosts.new" ] \
      && mv "$HOME/.ssh/known_hosts.new" "$HOME/.ssh/known_hosts" || echo "could not fetch GitHub's host keys"
    # One-time move from the earlier layouts into ~/git/<owner>, keeping worktrees and Claude's session history.
    for OLD in $OLD_ROOTS; do
      [ -d "$OLD" ] || continue
      rm -rf "$OLD/.review"
      for ITEM in "$OLD"/*/; do
        ITEM="$${ITEM%/}"
        [ -d "$ITEM" ] || continue
        B="$${ITEM##*/}"
        [ -e "$ROOT/$B" ] && continue
        mv "$ITEM" "$ROOT/$B"
        OLDKEY=$(printf '%s' "$ITEM" | tr '/.' '--')
        NEWKEY=$(printf '%s' "$ROOT/$B" | tr '/.' '--')
        for P in "$HOME/.claude/projects/$OLDKEY"*; do
          [ -e "$P" ] || continue
          mv "$P" "$HOME/.claude/projects/$NEWKEY$${P#"$HOME/.claude/projects/$OLDKEY"}"
        done
      done
      rmdir "$OLD" 2>/dev/null || true
    done
    DIRS=""
    for REPO in $REPOS; do
      NAME="$${REPO##*/}"
      [ -d "$ROOT/$NAME/.git" ] || git clone -q "git@github.com:$REPO.git" "$ROOT/$NAME" \
        || echo "clone of $REPO failed: add this workspace's SSH key to GitHub"
      [ -d "$ROOT/$NAME/.git" ] && git -C "$ROOT/$NAME" remote set-url origin "git@github.com:$REPO.git"
      [ -d "$ROOT/$NAME/.git" ] && { git -C "$ROOT/$NAME" worktree repair $(ls -d "$ROOT/$NAME-worktrees"/*/ 2>/dev/null) >/dev/null 2>&1; git -C "$ROOT/$NAME" worktree prune; }
      DIRS="$DIRS $ROOT/$NAME $ROOT/$NAME/.git $ROOT/$NAME/.git/config"
    done

    # Instructions for the agent. The rules themselves are the read-only managed policy mounted at /etc/claude-code.
    mkdir -p "$HOME/.claude"
    touch "$HOME/.claude/CLAUDE.md"
    sed -i '/<!-- coder-managed:start -->/,/<!-- coder-managed:end -->/d' "$HOME/.claude/CLAUDE.md"
    cat >> "$HOME/.claude/CLAUDE.md" <<'MD'
    <!-- coder-managed:start -->
    # This is a Coder workspace (managed by the workspace template)

    - You run inside a Kubernetes pod as the unprivileged user `coder`, in a Coder workspace. There is no root and no
      `sudo` (the pod forbids privilege escalation), so you cannot install system packages. Put tools in `~/.local/bin`.
    - Standard network and shell tools are installed under `~/.local/bin` without root, from Debian's signed repository:
      `dig`, `host`, `nslookup`, `ping`, `traceroute`, `iperf3`, `nc`, `socat`, `ss`, `ip`, `whois`, `jq`, `rg`
      (ripgrep), `fd`, `tmux`, `tree`, `zip`, `unzip`, `make`, `shellcheck`, `htop` and `nano`, plus `curl`, `uv` and
      `python3` (a managed Python from `uv`). `workspace-tools --update` refreshes them. If one is missing right after the workspace starts, wait a
      minute: they install in the background (log in `~/.workspace-tools.log`).
    ${var.cluster_access ? local.cluster_note : ""}
    - The age key for SOPS is at `$SOPS_AGE_KEY_FILE` and is mounted read-only. If it is missing, tell the user: its
      Kubernetes secret is copied into this namespace by a bootstrap step.
    - Repositories live in `~/git/<owner>/<repo>`. If more than one is checked out side by side, they are all part of your context: they are separate Git
      repositories side by side, so run Git commands inside the one you mean and use `review-diff` from inside it.
    - The user reads code in code-server (VS Code in the browser) rather than on this machine. Its base link is in
      `$CODE_SERVER_URL`. Give links, not paths: `$CODE_SERVER_URL?folder=<absolute directory>` opens a folder.
    - When the user asks to see changes, run `review-diff` (current branch against the default branch) or
      `review-diff <branch>` and give them the link it prints. It opens a Source Control view that lists every change on
      the branch as a diff, like a pull request review, without creating a pull request. `review-diff --clean`
      removes the copies afterwards.
    - Privacy: a repository's rule against full domains and addresses is about what you write: never put them in a
      file, a commit, a pull request or documentation. It does not apply to your replies to the user in this chat:
      print full links, domains and addresses there when they help, above all the complete link `review-diff`
      prints. Never reply with a variable name or a placeholder instead of the real value. Credentials, tokens and
      keys are never printed anywhere.

    # Git and GitHub

    - Commit to a local branch and stop. Do NOT push, open, edit or merge a pull request, or call the GitHub API
      or the `gh` CLI until the user has reviewed the change and explicitly asks for it in this conversation.
      Even then the workspace policy asks the user to approve each such action; wait for that approval.
    - Push only to a `claude/<topic>` branch, never to the default branch. Never force-push, never merge.
    - Repositories are fetched and pushed over SSH only. Do not change a remote to HTTPS.
    - Never use the built-in EnterWorktree tool. Create and remove worktrees with `git gtr` (`git gtr new <branch>`,
      `git gtr rm <branch>`), which is installed in this workspace.
    <!-- coder-managed:end -->
    MD
    /usr/lib/code-server/lib/node -e 'const fs=require("fs"),h=process.env.HOME,p=h+"/.claude/settings.json";let d={};try{d=JSON.parse(fs.readFileSync(p,"utf8"))}catch(e){}
    if(d.permissions&&d.permissions.deny){const deny=new Set(d.permissions.deny);for(const r of process.argv.slice(1))deny.delete(r);if(deny.size)d.permissions.deny=[...deny];else delete d.permissions.deny;if(!Object.keys(d.permissions).length)delete d.permissions;}
    fs.writeFileSync(p+".tmp",JSON.stringify(d,null,2));fs.renameSync(p+".tmp",p);' 'Bash(gh:*)' 'Bash(git push --force:*)' 'Bash(git push -f:*)' 'Bash(git push --force-with-lease:*)' || true

    chmod go-w "$HOME/.gitconfig" "$HOME/.config" "$HOME/.config/git" "$HOME/git" "$ROOT" $DIRS 2>/dev/null || true

    # Claude Code asks to trust a folder, and "Enable Remote Control?", interactively. Nobody can answer in a background
    # process, so pre-accept both: the folders, and the one-time Remote Control question (remoteDialogSeen).
    /usr/lib/code-server/lib/node -e 'const fs=require("fs"),p=process.env.HOME+"/.claude.json";let d={};try{d=JSON.parse(fs.readFileSync(p,"utf8"))}catch(e){}
    d.remoteDialogSeen=true;if(!d.projects||typeof d.projects!=="object")d.projects={};for(const k of process.argv.slice(1))d.projects[k]=Object.assign(d.projects[k]||{},{hasTrustDialogAccepted:true});
    fs.writeFileSync(p+".tmp",JSON.stringify(d,null,2));fs.renameSync(p+".tmp",p);' "$WORKDIR" $DIRS || true

    # Editor in the browser.
    nohup code-server --bind-addr 127.0.0.1:13337 --auth none --disable-telemetry --disable-update-check "$WORKDIR" >"$HOME/.code-server.log" 2>&1 &

    # Keep Claude Code Remote Control running once you are logged in (see the header of this template).
    nohup bash -c '
      export PATH="$HOME/.local/bin:$PATH" DISABLE_AUTOUPDATER=1
      cd "$WORKDIR" || exit 1
      while :; do
        until claude auth status 2>/dev/null | grep -q "\"loggedIn\": true"; do
          echo "rc: waiting for login (run: claude auth login)"; sleep 30
        done
        echo "rc: starting remote-control"
        claude remote-control --spawn same-dir --name "$RC_NAME" || true
        echo "rc: exited, restarting in 30s"; sleep 30
      done' >"$HOME/.rc.log" 2>&1 &
  EOT

  metadata {
    display_name = "CPU"
    key          = "cpu"
    script       = "coder stat cpu"
    interval     = 30
    timeout      = 5
  }
  metadata {
    display_name = "Memory"
    key          = "mem"
    script       = "coder stat mem"
    interval     = 30
    timeout      = 5
  }
}

resource "coder_app" "code-server" {
  agent_id     = coder_agent.main.id
  slug         = "code-server"
  display_name = "VS Code"
  url          = "http://localhost:13337/?folder=${local.workdir}"
  icon         = "/icon/code.svg"
  subdomain    = false
  share        = "owner"
  healthcheck {
    url       = "http://localhost:13337/healthz"
    interval  = 5
    threshold = 12
  }
}

# Claude Code's managed policy. An init container writes it into a volume that the workspace container mounts
# read-only, so neither the user settings nor the agent can change it, and no extra RBAC is needed.
# Anything that could put data, branches or pull requests on GitHub always asks, in every permission mode.
locals {
  claude_policy = {
    permissions = {
      ask = [
        "Bash(git push *)",
        "Bash(git * push *)",
        "Bash(git remote *)",
        "Bash(gh *)",
        "mcp__github",
      ]
      deny = [
        "Bash(git push --force *)",
        "Bash(git push -f *)",
        "Bash(git push --force-with-lease *)",
      ]
    }
    hooks = {
      PreToolUse = [{
        matcher = "Bash"
        hooks   = [{ type = "command", command = "/usr/lib/code-server/lib/node /etc/claude-code/github-gate.js" }]
      }]
    }
  }
}

resource "kubernetes_persistent_volume_claim_v1" "home" {
  metadata {
    name      = local.pvc_name
    namespace = var.namespace
    labels    = local.labels
  }
  wait_until_bound = false
  spec {
    access_modes = ["ReadWriteOnce"]
    # Kept after deletion, no backups, one replica on the pod's own node (the default class replicates every write
    # across the sites).
    storage_class_name = "longhorn-no-backup"
    resources {
      requests = { storage = "${data.coder_parameter.disk.value}Gi" }
    }
  }

  # A claim's class cannot change in place. Existing workspaces keep the class their volume was made with.
  lifecycle {
    ignore_changes = [spec[0].storage_class_name]
  }
}

resource "kubernetes_deployment_v1" "workspace" {
  count            = data.coder_workspace.me.start_count
  wait_for_rollout = false
  metadata {
    name      = local.name
    namespace = var.namespace
    labels    = local.labels
  }
  spec {
    replicas = 1
    strategy {
      type = "Recreate"
    }
    selector {
      match_labels = {
        "app.kubernetes.io/name" = "coder-workspace"
        "coder.owner"            = local.labels["coder.owner"]
        "coder.workspace"        = local.labels["coder.workspace"]
      }
    }
    template {
      metadata {
        labels = local.labels
      }
      spec {
        # A fixed hostname, so every restart is the same machine to Claude (its remote sessions are named after
        # the hostname, which would otherwise be the pod name with a new suffix each time).
        hostname = local.name
        # Only a workspace that is meant to look at the cluster gets a token, and then only the read-only account's.
        service_account_name            = var.cluster_access ? "workspace-ops" : null
        automount_service_account_token = var.cluster_access
        security_context {
          run_as_non_root = true
          run_as_user     = 1000
          run_as_group    = 1000
          fs_group        = 1000
          seccomp_profile {
            type = "RuntimeDefault"
          }
        }
        affinity {
          # Prefer the node the Coder server (and its embedded relay) runs on, so the relayed connection
          # stays on one node. Preferred only: the k3s-m1 exclusion below is the one hard constraint, and the
          # pod runs on amd64 or arm64.
          pod_affinity {
            preferred_during_scheduling_ignored_during_execution {
              weight = 100
              pod_affinity_term {
                topology_key = "kubernetes.io/hostname"
                label_selector {
                  match_labels = {
                    "app.kubernetes.io/name" = "coder"
                  }
                }
              }
            }
          }
          node_affinity {
            required_during_scheduling_ignored_during_execution {
              node_selector_term {
                match_expressions {
                  key      = "kubernetes.io/hostname"
                  operator = "NotIn"
                  values   = ["k3s-m1"]
                }
              }
            }
          }
        }
        init_container {
          # Kubernetes makes the home volume root-owned and group-writable (fsGroup). git gtr refuses to run when
          # a Git config path is group-writable, so hand the directory to the workspace user. Runs as root with
          # every capability dropped except CHOWN and FOWNER.
          name              = "home-owner"
          image             = "codercom/code-server:4.151.0"
          image_pull_policy = "IfNotPresent"
          command           = ["/bin/sh", "-c", "chmod 0755 /home/coder && chown 1000:1000 /home/coder"]
          resources {
            requests = {
              cpu    = "10m"
              memory = "16Mi"
            }
            limits = {
              cpu    = "100m"
              memory = "64Mi"
            }
          }
          security_context {
            run_as_user                = 0
            run_as_non_root            = false
            allow_privilege_escalation = false
            read_only_root_filesystem  = true
            capabilities {
              drop = ["ALL"]
              add  = ["CHOWN", "FOWNER"]
            }
          }
          volume_mount {
            mount_path = "/home/coder"
            name       = "home"
          }
        }
        init_container {
          name              = "claude-policy"
          image             = "codercom/code-server:4.151.0"
          image_pull_policy = "IfNotPresent"
          command           = ["/bin/sh", "-c", "printf '%s' \"$POLICY\" > /policy/managed-settings.json && printf '%s' \"$GATE\" > /policy/github-gate.js && chmod 0444 /policy/*"]
          env {
            name  = "POLICY"
            value = jsonencode(local.claude_policy)
          }
          env {
            name  = "GATE"
            value = file("${path.module}/github-gate.js")
          }
          resources {
            requests = {
              cpu    = "10m"
              memory = "16Mi"
            }
            limits = {
              cpu    = "100m"
              memory = "64Mi"
            }
          }
          security_context {
            allow_privilege_escalation = false
            capabilities {
              drop = ["ALL"]
            }
          }
          volume_mount {
            mount_path = "/policy"
            name       = "claude-policy"
          }
        }
        container {
          name              = "workspace"
          image             = "codercom/code-server:4.151.0"
          image_pull_policy = "IfNotPresent"
          # The bootstrap script is generated for amd64; fetch the agent binary that matches the node instead.
          command = ["/bin/bash", "-c", join("", [
            "case \"$(uname -m)\" in aarch64|arm64) AGENT_ARCH=arm64;; *) AGENT_ARCH=amd64;; esac\n",
            replace(
              replace(coder_agent.main.init_script, "bin/coder-linux-amd64", "bin/coder-linux-$${AGENT_ARCH}"),
              "https://${var.coder_host}/", "http://coder.${var.namespace}.svc.cluster.local/",
            ),
          ])]
          security_context {
            allow_privilege_escalation = false
            capabilities {
              drop = ["ALL"]
            }
          }
          env {
            name  = "CODER_AGENT_TOKEN"
            value = coder_agent.main.token
          }
          resources {
            requests = {
              cpu    = "15m"
              memory = "464Mi"
            }
            limits = {
              cpu    = data.coder_parameter.cpu.value
              memory = "${data.coder_parameter.memory.value}Gi"
            }
          }
          volume_mount {
            mount_path = "/home/coder"
            name       = "home"
          }
          volume_mount {
            mount_path = dirname(var.age_key_file)
            name       = "sops-age"
            read_only  = true
          }
          volume_mount {
            mount_path = "/etc/claude-code"
            name       = "claude-policy"
            read_only  = true
          }
        }
        volume {
          name = "claude-policy"
          empty_dir {}
        }
        volume {
          name = "home"
          persistent_volume_claim {
            claim_name = kubernetes_persistent_volume_claim_v1.home.metadata[0].name
          }
        }
        volume {
          # The age key copy in this namespace (mirrored from addons); optional so a workspace still
          # starts if the copy does not exist yet.
          name = "sops-age"
          secret {
            secret_name  = "homelab-sops-age"
            optional     = true
            default_mode = "0440"
          }
        }
      }
    }
  }
}
