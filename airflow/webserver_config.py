"""FAB OAuth configuration for Authentik; deployment values supply the credentials."""

import os

from airflow.providers.fab.auth_manager.security_manager.override import FabAirflowSecurityManagerOverride
from flask_appbuilder.const import AUTH_OAUTH

ISSUER = os.environ["AIRFLOW_OIDC_ISSUER"]
AUTH_TYPE = AUTH_OAUTH
# Authentik decides who may reach Airflow. A user it admits gets an account on
# first sign-in with the Public role, which carries no permissions; an admin
# grants more afterwards.
AUTH_USER_REGISTRATION = True
AUTH_USER_REGISTRATION_ROLE = "Public"
AUTH_ROLES_SYNC_AT_LOGIN = False


class AuthentikSecurityManager(FabAirflowSecurityManagerOverride):
    """Follow the standard OIDC claims.

    Flask-AppBuilder's built-in ``authentik`` mapping stores ``preferred_username``
    in the email field and never refreshes an existing user, so Airflow showed no
    email and kept stale names. Map the real claims and keep email and name in
    step with Authentik at every sign-in.

    The FAB provider refuses to start unless this extends
    ``FabAirflowSecurityManagerOverride`` (the older ``AirflowSecurityManagerV2``
    is only its parent). The ID token's signature is checked against Authentik's
    published keys by Flask-AppBuilder; never set ``verify_signature`` to False.
    """

    def oauth_user_info(self, provider, response=None):
        if provider != "authentik":
            return super().oauth_user_info(provider, response)
        claims = self._get_authentik_token_info(response["id_token"])
        return {
            "username": claims.get("preferred_username") or claims.get("nickname"),
            "email": claims.get("email", ""),
            "first_name": claims.get("given_name") or claims.get("name", ""),
            "last_name": claims.get("family_name", ""),
            "role_keys": claims.get("groups", []),
        }

    def auth_user_oauth(self, userinfo):
        user = super().auth_user_oauth(userinfo)
        if user is not None:
            self._sync_profile(user, userinfo)
        return user

    def _sync_profile(self, user, userinfo):
        changes = {}
        for field in ("email", "first_name"):
            value = userinfo.get(field)
            # An empty claim never overwrites an email or first name.
            if value and getattr(user, field) != value:
                changes[field] = value
        # No family name in Authentik is a real answer: clear a stale one.
        last_name = userinfo.get("last_name")
        if last_name is not None and user.last_name != last_name:
            changes["last_name"] = last_name
        if changes:
            for field, value in changes.items():
                setattr(user, field, value)
            self.update_user(user)


SECURITY_MANAGER_CLASS = AuthentikSecurityManager

OAUTH_PROVIDERS = [
    {
        "name": "authentik",
        "token_key": "access_token",
        "remote_app": {
            "client_id": os.environ["AIRFLOW_OIDC_CLIENT_ID"],
            "client_secret": os.environ["AIRFLOW_OIDC_CLIENT_SECRET"],
            "server_metadata_url": ISSUER.rstrip("/") + "/.well-known/openid-configuration",
            "client_kwargs": {
                "scope": "openid profile email",
                "code_challenge_method": "S256",
            },
        },
    },
]
