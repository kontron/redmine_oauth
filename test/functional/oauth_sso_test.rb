# frozen_string_literal: true

# Redmine plugin OAuth
#
# Gregory Colpart <reg@debian.org>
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

require File.expand_path('../../integration_test', __FILE__)

# Functional tests for OAuth single sign-on account password handling.
class OauthSsoTest < RedmineOAuth::Test::IntegrationTest
  def setup
    super
    @user = User.find_by!(login: 'jsmith')
  end

  def test_migration_disables_password_and_revokes_existing_credentials
    recovery = Token.create!(user: @user, action: 'recovery')
    autologin = Token.create!(user: @user, action: 'autologin')
    session_token = Token.create!(user: @user, action: 'session')
    api = Token.create!(user: @user, action: 'api')
    AuthSourceOauth.bind!(@user)
    assert_instance_of AuthSourceOauth, @user.reload.auth_source
    assert_not @user.check_password?('jsmith')
    assert_not @user.change_password_allowed?
    assert_equal '', @user.hashed_password
    assert_equal '', @user.salt
    assert_not Token.exists?(recovery.id)
    assert_not Token.exists?(autologin.id)
    assert_not Token.exists?(session_token.id)
    assert Token.exists?(api.id)
  end

  def test_repeated_login_keeps_current_sessions
    AuthSourceOauth.bind!(@user)
    token = Token.create!(user: @user, action: 'session')
    AuthSourceOauth.bind!(@user)
    assert Token.exists?(token.id)
  end

  def test_new_user_has_no_password
    user = User.new(login: 'sso-new', firstname: 'New', lastname: 'User', mail: 'sso-new@example.com')
    AuthSourceOauth.bind!(user)
    user.activate
    user.save!
    assert_not user.reload.change_password_allowed?
    assert_equal '', user.hashed_password
  end

  def test_admin_assignment_to_sso_clears_password_and_recovery_tokens
    token = Token.create!(user: @user, action: 'recovery')
    @user.auth_source = AuthSourceOauth.sso_source!
    @user.save!
    assert_equal '', @user.reload.hashed_password
    assert_not Token.exists?(token.id)
  end

  def test_old_recovery_token_cannot_be_consumed
    AuthSourceOauth.bind!(@user)
    token = Token.create!(user: @user, action: 'recovery')
    with_settings lost_password: '1' do
      post '/account/lost_password', params: { token: token.value,
                                               new_password: 'changed123!',
                                               new_password_confirmation: 'changed123!' }
      assert_redirected_to signin_path
    end
    assert_not Token.exists?(token.id)
    assert_equal '', @user.reload.hashed_password
  end

  def test_new_recovery_request_is_refused
    AuthSourceOauth.bind!(@user)
    with_settings lost_password: '1' do
      post '/account/lost_password', params: { mail: @user.mail }
      assert_redirected_to signin_path
      assert_equal I18n.t(:notice_account_lost_email_sent), flash[:notice]
    end
    assert_not Token.exists?(user_id: @user.id, action: 'recovery')
  end

  def test_local_administrator_is_untouched
    admin = User.find_by!(login: 'admin')
    original = admin.hashed_password
    AuthSourceOauth.bind!(@user)
    assert_equal original, admin.reload.hashed_password
    assert admin.change_password_allowed?
  end
end
