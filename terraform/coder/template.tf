# One template, one workspace per repository: the workspace's `repo` parameter picks the repository.
#
# Workspaces reach Coder through its in-cluster Service, not the public hostname.

locals {
  template_vars = {
    namespace  = "devops"
    coder_host = local.coder_host
    # Comma-separated GitHub owners (user or organization) offered by the workspace's owner dropdown.
    owners = data.sops_file.secrets.data["owners"]
    # Where the age key is mounted in workspaces, and the email commits are made with.
    age_key_file = data.sops_file.secrets.data["age_key_file"]
    git_email    = data.sops_file.secrets.data["git_email"]
    git_name     = data.sops_file.secrets.data["git_name"]
    # This one looks after the cluster, so it gets the workspace-ops account (read-only outside the sandbox namespace); the other template gets none.
    cluster_access = "true"
  }

  # A new version is created whenever the template files or variables change; its name must change too.
  template_hash = nonsensitive(substr(sha1(join("", concat(
    [for f in sort(tolist(fileset("${path.module}/template", "**"))) : filesha1("${path.module}/template/${f}")],
    [for k, v in local.template_vars : "${k}=${v}"],
  ))), 0, 10))
}

# A second template, from the same files, for a group of repositories checked out side by side in one workspace.
# Which repositories, and the key used to reach them, come from the encrypted secrets; nothing identifying is in
# this repository. The key itself is a Kubernetes Secret defined in the Coder values.
locals {
  env_vars = merge(local.template_vars, {
    owners         = ""
    rc_name        = data.sops_file.secrets.data["env_display_name"]
    repos          = data.sops_file.secrets.data["env_repos"]
    cluster_access = "false"
  })
  env_hash = nonsensitive(substr(sha1(join("", concat(
    [for f in sort(tolist(fileset("${path.module}/template", "**"))) : filesha1("${path.module}/template/${f}")],
    [for k, v in local.env_vars : "${k}=${v}"],
  ))), 0, 10))
}

resource "coderd_template" "env" {
  name         = nonsensitive(data.sops_file.secrets.data["env_template_name"])
  display_name = nonsensitive(data.sops_file.secrets.data["env_display_name"])
  description  = "Several repositories side by side in one workspace, with Claude Code Remote Control, code-server and the same tools and rules."
  icon         = "/icon/code.svg"

  versions = [{
    name      = "v-${local.env_hash}"
    directory = "${path.module}/template"
    active    = true
    message   = "Managed by terraform/coder"
    tf_vars = [for k, v in local.env_vars : {
      name  = k
      value = v
    }]
  }]
}

resource "coderd_template" "ai_dev" {
  name         = "ai-dev"
  display_name = "AI dev (Claude Code)"
  description  = "One workspace per GitHub repository, with Claude Code Remote Control, code-server, git, sops, kubectl, helm and uv."
  icon         = "/icon/code.svg"

  versions = [{
    name      = "v-${local.template_hash}"
    directory = "${path.module}/template"
    active    = true
    message   = "Managed by terraform/coder"
    tf_vars = [for k, v in local.template_vars : {
      name  = k
      value = v
    }]
  }]
}
