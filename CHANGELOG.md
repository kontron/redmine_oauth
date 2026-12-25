Changelog for Redmine OAuth
===========================

4.2.7 *????-??-??*
------------------

4.2.6 *2026-12-25*
------------------

    Custom role names

* New: #164 - Open redirect warning in logs
* Bug: #163 - Sudo mode re-authentication stores full form params in session, causing CookieOverflow
* Bug: #162 - Re-authenticate OAuth users for sudo mode in AJAX requests
* New: #160 - Custom login and admin role names, optional creation of missing groups

4.2.5 *2026-11-27*
------------------

    Email verification policy

* New: #157  - Fix 422 with parallel OAuth logins
* New: #156 - Tie email verification policy to the configured user identifier
* New: #155 - Make email verification a per-provider policy tied to Identify user by
* New: #153 - Add a per-provider option to allow login when email_verified is false

4.2.4 *2026-11-16*
------------------

    Identify users by uid
    Italian localization
    Redmine 6.1 in CI

* New: Italian localization
* New: GitHub CI runs the tests against Redmine 6.1 as well as 7.0
* New: Identify users by the provider's immutable user ID (uid), e.g. Azure AD oid
* Bug: IMAP task ignores ssl=false and starttls=false options
* Security: Reflected XSS in the error message on the login page
* Security: Sudo mode skipped for AJAX requests
* Security: Sudo mode re-authentication does not verify the code and the user
* Security: Google hosted domain (hd) restriction bypassed by accounts without the hd claim
* Security: Group roles and administrator rights applied to locked and pending accounts
* Security: Client secret displayed in the provider's form
* Security: Login button's text and provider's name rendered as raw HTML on the login page
* Security: Audience of Azure AD and Keycloak tokens not checked
* Security: Logout URL parameters not encoded
* Security: User roles key used as a regular expression
* Docs: Security considerations
* Security: Email marked as not verified by the provider (email_verified claim) accepted
* New: Option to require a verified email (email_verified claim)
* New: Clearer message when the provider does not return an email address
* Bug: Provider controller tests not running

4.2.3 *2026-10-05*
------------------
    
    Login button's custom style

* New: #144 - OAuth request state can overflow cookie-backed session
* New: #143 - Add checkbox to disable custom button color

4.2.2 *2026-08-19*
------------------

    Bug fixing

* Bug: #141 - Azure AD truncates last_name field

4.2.1 *2026-08-11*
------------------

    Hidden access to the login page
    French localization update

* New: #140 - Update french locale
* New: #139 - Hidden access to login page
* New: #138 - Increase size of custom provider Scope to 256 characters
* New: #137 - Increase scope length for Custom provider
* Bug: #95 - OAuth users cannot confirm password for sensitive actions (Administration, settings, etc.)

4.2.0 *2026-07-07*
------------------

    Redmine 7.0 compatibility

* New: #135 - Support for Redmine 7
* New: #134 - Fix boot crash on Redmine 7.0 / Rails 8: assign model_object instead of using removed DSL
* New: #133 - OauthProvidersController crashes app on boot with Redmine 7.0 / Rails 8 (removed model_object DSL)

4.1.0 *2026-06-26*
------------------

    Bug fixing

* Bug: #132 - Avoid max_age empty parameter on authorize_url

4.0.9 *2026-06-23*
------------------

    Sudo mode

* New: #131 - Migration fails with Data too long for column 'custom_auth_endpoint' when migrating existing settings
* New: #130 - Custom provider: OAuth/Token endpoint fields limited to 80 characters
* New: #95 - OAuth users cannot confirm password for sensitive actions (Administration, settings, etc.)

4.0.8 *2026-05-29*
------------------

    Bugs fixing

* Bug: #128 - Fix oauth_provider lookup in imap.rb
* Bug: #98 - Cookie overflow

4.0.7 *2026-05-20*
------------------

    Update more user parameters
    GitLab provider fixed
    Increased length of site and client_id fields

* New: #123 - Increase limit for site and client_id fields
* Bug: #122 - Error during migration from 3.0.9 to 4.0.6 (ERROR: value too long for type character varying(60))
* Bug: #125 - Errors when using GitLab as provider typebugSomething isn't working
* Bug: #126 - DataFlattener causes issues when parsing user roles for Custom oauth provider
* New: #127 - Request: option to update more user parameters on login

4.0.6 *2026-04-08*
------------------

    Bugs fixing

* Bug: #120 - Undefined method 'url_parameters' for an instance of OauthProvider

4.0.5 *2026-04-02*
------------------

    Domain based self-registration

* New: #112 - Add DataFlattener for nested data
* Bug: #115 - Fix redirect loop when OAuth-only login is enabled
* New: #116 - Add domain-based OAuth self-registration (auto-activate allowlist)
* Bug: #118 - Cannot save "Alterative name" and "URL parameters"

4.0.4 *2026-03-03*
------------------

    Bugs fixing

* New: #110 - oauth_providers table "site" column length is too short (40 chars)
* Bug: #111 - Undefined method 'url_parameters' for an instance of OauthProvider

4.0.3 *2026-02-24*
------------------

    Bugs fixing

* Bug: #109 - Redirect after login doesn't work

4.0.2 *2026-02-18*
------------------

    OAuth URL parameters

* New: #107 - Add support different title and button
* New: #106 - Add support for args
 
4.0.2

4.0.1 *2026-02-15*
------------------

    Bugs fixing

* Bug: #105 - Validation failed: Site cannot be blank

4.0.0 *2026-02-12*
------------------

    Multiple Authorization providers

IMPORTANT:

During the database migration is an existing OAuth provider's configuration migrated from the plugin's settings into
OAuth providers available in the Administration.

* New #82 - Ability of multiple authentication sources (multi-tenant)

3.0.9 *2026-01-23*
------------------

* New #102 - Automatic user creation should prefer custom firstname/lastname field over splitting by name, and add better fallback for no custom field
* Bug #103 - Fix Keycloak logout error when id_token is empty

3.0.8 *2025-10-03*
------------------

    Matching users by login
    Redmine 6.1 compatibility

* Bug #98 - Cookie overflow
* New #97 - Matching users by username instead of e-mail

3.0.7 *2025-09-17*
------------------

    Case insensitive email for identification of users

* New #92 - Email check is case-sensitive
* New #91 - First time login experience?
* Bug #93 - Fix enable group roles label

3.0.6 *2025-09-05*
------------------

    Keycloak v18 support

* New #89 - Faraday/OAuth2 path joining issue
* Bug #88 - AzureAD/Entra ID - ID token
* New #87 - Can't fully sign out from Redmine when using Keycloak provider
* New #85 - Feat: Add group syncing
* New #84 - Feat: Make custom name available for every provider
* New #83 - Feat: Add forced OAuth

3.0.5 *2025-07-07*
------------------
    
    Change of the license from GNU GPL v2 to v3

* New: #80 - Make OAuth version v2.0 default for Azure provider
* New: #81 - GNU GPL v2 -> v3 

3.0.4 *2025-05-09*
------------------

    IMAP support for other OAuth providers

* New: #77 receive_imap does not work

3.0.3 *2025-03-28*
------------------

    GitHub OAuth support

* New: #73 - GitHub OAuth support?
* Bug: #70 - Self-registration automatic account activation result in session expired

3.0.2 *2025-01-09*
------------------

    PKCE (Proof Key for Code Exchange) support 

* New: #69 - Add PKCE support to redmine_oauth_controller

3.0.1 *2024-12-06*
------------------

* Bug: #64 - Adds custom_uid_field and custom_email_field to RedmineOauth class

3.0.0 *2024-12-06*
------------------

    Redmine 6

* Bug: #62 - Keycloak logout url fix
* Bug: #61 - OAuth logout
* New: #60 - Redmine 6 
* New: #59 - Issue with authentication against MS Entra ID

2.2.8 *2024-10-24*
------------------

    Spanish localization update

* New: #55 - Added more spanish translates

2.2.7 *2024-10-14*
------------------

    Bug fixing 

* Bux: #52 - Self-Registration Behavior with Google Login 


2.2.6 *2024-10-10*
------------------

    Spanish localization fix

* Bug: #51 - Text is spanish by default

2.2.5 *2024-10-09*
------------------

    Spanish localization
    An automatic update of user's name based on data from OAuth
    Authorization based on roles provided from OAuth
    Automatic logon
    SSO Logoff

* New: #50 - Added file with language spanish (Spain) "es_ES"
* New: #43 - Setting username automatically
* New: #36 - Require a certain role or group membership to allow login
* New: #32 - Option to skip manual button press requirement if redmine_oauth only authentication method

2.2.4 *2024-07-23*
------------------

    Bugs fixing

* Bug: #46 - IMAP: Invalid client secret provided 

2.2.3 *2024-07-18*
------------------

    Client secret encrypted
    Configurable provider's fields for the first and last name

* New: #45 - Add configuration fields for mapping of first name and last name values
* New: #44 - Encrypt client_secret

2.2.2 *2024-07-04*
------------------

    Separated self-registartion

* New: #42 - Add standalone self-registration setting
* New: #41 - Update README.md
* New: #39 - Decouple self-registration and OIDC registration 

2.2.1 *2024-06-04*
------------------

    An option to hide the login form
    Do not require a password change or 2FA initialization if OAuth is being used

* New: #31 - Enhance Keycloak documentation
* New: #30 - Incentive to use this plugin (tighten password rules / co-usage of oauth2 login)
* New: #28 - Is it possible to hide the normal login/password prompt through config when a instance just needs OAuth login

2.2.0 *2024-03-05*
------------------

    Custom OIDC provider

* New: #24 - Custom OIDC provider

2.1.5 *2024-01-15*
------------------

    French localisation

* New: #23 - [Locales] Add french translation 

2.1.4 *2024-01-12*
------------------
    
    Autologin
    Google OAuth provider
    Keycloak OAuth provider

* New: #22 - About feature requests and providers enhancement
* New: #21 - Autologin enhancement

2.1.3 *2023-11-20*
------------------

    IMAP authentication fix

* Bug: #20 - connection closed

2.1.2 *2023-11-15*
------------------

    Redmine 5.1.x required (no more conflict with net-imap gem)

2.1.1 *2023-06-02*
------------------

    GitLab enhancement

2.1.0 *2023-06-02*
------------------

    GitLab OAuth provider

* New: #12 - Add support for GitLab OAuth provider

2.0.2 *2023-02-10*
------------------

    Back URL

* Bug: #8 - back_url bug

2.0.1 *2022-12-23*
------------------

    Invalid credentials error

2.0.0 *2022-11-08*
------------------

    Receive IMAP over OAuth rake task

1.0.4 *2022-10-26*
------------------

    Users' last connection timestamp

1.0.3 *2022-10-18*
------------------

    Right processing of locked users

1.0.2 *2022-10-10*
------------------

    German localisation

1.0.1 *2022-10-07*
------------------

    Okta OAuth provider
    Cross Site Request Forgery implementation
    OAuth login button facelift

1.0.0 *2022-09-16*
------------------

    Azure AD OAuth provider
