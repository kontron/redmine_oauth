# frozen_string_literal: true

# Redmine plugin OAuth
#
# Karel Pičman <karel.picman@kontron.com>
#
# This file is part of Redmine OAuth plugin.
#
# Redmine OAuth plugin is free software: you can redistribute it and/or modify it under the terms of the GNU General
# Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any
# later version.
#
# Redmine OAuth plugin is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even
# the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License for
# more details.
#
# You should have received a copy of the GNU General Public License along with Redmine OAuth plugin. If not, see
# <https://www.gnu.org/licenses/>.

module RedmineOauth
  module Patches
    # AccountController patch
    module AccountControllerPatch
      ################################################################################################################
      # Overridden methods

      def login
        # The password form opened with ?nosso posts nosso back, so its POST reaches the password check too
        return super if params.include?(:nosso)

        # If cookie is blank and we are in "OAuth Only" mode,
        # force the first provider instead of falling through to the standard login box
        if cookies[:oauth_autologin].blank? && RedmineOauth.oauth_only_login?
          first_provider = OauthProvider.first&.id
          return redirect_to oauth_path(back_url: params[:back_url], oauth_provider: first_provider) if first_provider
        end

        return super if request.post? || cookies[:oauth_autologin].blank?

        redirect_to oauth_path(back_url: params[:back_url], oauth_provider: cookies[:oauth_autologin])
      end

      # Reject recovery requests for SSO accounts, including previously issued tokens.
      def lost_password
        value = params[:token] || session[:password_recovery_token]
        if value.present?
          token = Token.find_token('recovery', value.to_s)
          if token&.user&.auth_source.is_a?(AuthSourceOauth)
            token.destroy!
            session.delete(:password_recovery_token)
            flash[:error] = l(:notice_can_t_change_password)
            return redirect_to signin_path
          end
        end
        super
      end

      def logout
        cookies.delete :oauth_autologin
        return super if User.current.anonymous? || !request.post? || !RedmineOauth.oauth_logout? ||
                        session[:oauth_login].blank?

        oauth_provider = OauthProvider.find(session[:oauth_login])
        session.delete :oauth_login
        site = oauth_provider.site
        url = signout_url
        case oauth_provider.oauth_name
        when 'Azure AD'
          logout_user
          id = oauth_provider.client_id
          query = URI.encode_www_form(post_logout_redirect_uri: url)
          redirect_to "#{site}/#{ERB::Util.url_encode(id)}/oauth2/logout?#{query}", allow_other_host: true
        when 'Custom'
          logout_user
          redirect_to oauth_provider.custom_logout_endpoint, allow_other_host: true
        when 'GitLab', 'Google'
          Rails.logger.info "#{oauth_provider.oauth_name} logout not implement"
          super
        when 'Keycloak'
          logout_user
          tenant_id = oauth_provider.tenant_id
          client_id = oauth_provider.client_id
          id_token = session[:oauth_id_token]
          session.delete :oauth_id_token
          query = URI.encode_www_form(
            { client_id: client_id, post_logout_redirect_uri: url, id_token_hint: id_token.presence }.compact
          )
          redirect_to "#{site}/realms/#{ERB::Util.url_encode(tenant_id)}/protocol/openid-connect/logout?#{query}",
                      allow_other_host: true
        when 'Okta'
          logout_user
          id_token = session[:oauth_id_token]
          session.delete :oauth_id_token
          query = URI.encode_www_form(id_token_hint: id_token, post_logout_redirect_uri: url)
          redirect_to "#{site}/oauth2/v1/logout?#{query}", allow_other_host: true
        else
          super
        end
      rescue StandardError => e
        Rails.logger.error e.message
        flash['error'] = ERB::Util.html_escape(e.message)
        redirect_to signin_path
      end
    end
  end
end

AccountController.prepend RedmineOauth::Patches::AccountControllerPatch
