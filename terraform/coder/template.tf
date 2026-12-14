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
  }

  # A new version is created whenever the template files or variables change; its name must change too.
  template_hash = nonsensitive(substr(sha1(join("", concat(
    [for f in sort(tolist(fileset("${path.module}/template", "**"))) : filesha1("${path.module}/template/${f}")],
    [for k, v in local.template_vars : "${k}=${v}"],
  ))), 0, 10))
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
