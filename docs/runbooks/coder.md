# Coder

Self-hosted remote development environments ([Coder](https://coder.com/docs), Community edition). Each
workspace is its own pod. Access is limited to administrators through Authentik.

## First setup

1. Let ArgoCD sync the `coder` app. The database is the shared Postgres.
2. Create the first owner, then create your own user as an OIDC user with the owner role, so your first
   Authentik sign-in links to it. Remove the temporary first user afterwards.
3. Create a workspace template. Coder includes a Kubernetes starter template.

## Use

Open Coder from the dashboard, sign in with Authentik and create a workspace from a template. Workspaces
and their volumes are kept until you delete them.
