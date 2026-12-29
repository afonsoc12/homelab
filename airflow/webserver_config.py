"""Stock FAB OAuth configuration; deployment values supply the credentials."""

import os

from flask_appbuilder.const import AUTH_OAUTH

ISSUER = os.environ["AIRFLOW_OIDC_ISSUER"]
AUTH_TYPE = AUTH_OAUTH
# Authentik decides who may reach Airflow. A user it admits gets an account on
# first sign-in with the Public role, which carries no permissions; an admin
# grants more afterwards.
AUTH_USER_REGISTRATION = True
AUTH_USER_REGISTRATION_ROLE = "Public"
AUTH_ROLES_SYNC_AT_LOGIN = False

OAUTH_PROVIDERS = [
    {
        "name": "authentik",
        "token_key": "access_token",
        "remote_app": {
            "client_id": os.environ["AIRFLOW_OIDC_CLIENT_ID"],
            "client_secret": os.environ["AIRFLOW_OIDC_CLIENT_SECRET"],
            "server_metadata_url": ISSUER.rstrip("/") + "/.well-known/openid-configuration",
            "client_kwargs": {
                "scope": "openid profile",
                "code_challenge_method": "S256",
            },
        },
    },
]
