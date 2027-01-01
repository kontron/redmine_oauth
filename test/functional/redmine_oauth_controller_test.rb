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

require File.expand_path('../../integration_test', __FILE__)

# OAuth controller test
class RedmineOauthControllerTest < RedmineOAuth::Test::IntegrationTest
  include Redmine::I18n

  def setup
    super
    @keylock_provider = OauthProvider.find(1)
    @invalid_provider = OauthProvider.find(2)
    @jsmith = User.find_by(login: 'jsmith')
    @oauth_provider = OauthProvider.find(1)
  end

  def test_oauth
    get "/oauth?oauth_provider=#{@invalid_provider.id}"
    assert_redirected_to signin_path
    assert_equal l(:oauth_invalid_provider), flash[:error]
  end

  def test_oauth_url_concatenation_for_keycloak
    get "/oauth?oauth_provider=#{@keylock_provider.id}"
    assert_redirected_to(%r{^https://example\.com/sso/realms/redmine/protocol/})
  end

  def test_oauth_url_for_azure
    { nil => '', '' => '', 'v2.0' => 'v2.0/' }.each do |version, path|
      @keylock_provider.update! oauth_name: 'Azure AD', oauth_version: version
      get "/oauth?oauth_provider=#{@keylock_provider.id}"
      assert_redirected_to(%r{^https://example\.com/redmine/oauth2/#{path}authorize\?})
      client = RedmineOauth::OauthClient.client(@keylock_provider)
      assert_equal "https://example.com/redmine/oauth2/#{path}token", client.token_url
    end
  end

  def test_oauth_keeps_transient_state_out_of_session
    get "/oauth?oauth_provider=#{@keylock_provider.id}&back_url=/my/account"

    assert_nil session[:oauth_provider]
    assert_nil session[:back_url]
    assert_nil session[:oauth_csrf_token]
    assert_nil session[:code_verifier]
    assert(cookies.to_hash.any? { |name, value| name.start_with?('redmine_oauth_request_state_') && value.present? })
  end

  def test_oauth_callback_accepts_state_from_request_cookie
    get "/oauth?oauth_provider=#{@keylock_provider.id}"
    state = URI.decode_www_form(URI.parse(response.location).query).to_h.fetch('state')

    get "/oauth2callback?state=#{state}&code=unused"

    assert_response :found
  end

  def test_oauth_callback_accepts_states_of_parallel_requests
    # E.g. several tabs restored at once, each redirected to the provider
    states = Array.new(2) do
      get "/oauth?oauth_provider=#{@keylock_provider.id}"
      URI.decode_www_form(URI.parse(response.location).query).to_h.fetch('state')
    end
    OAuth2::Strategy::AuthCode.any_instance.stubs(:get_token).raises(StandardError, 'Token requested')

    states.each do |state|
      get "/oauth2callback?state=#{state}&code=unused"
      assert_redirected_to signin_path
      assert_equal 'Token requested', flash[:error]
    end
  end

  def test_oauth_does_not_reflect_provider_id
    get '/oauth', params: { oauth_provider: '<img src=x onerror=alert(1)>' }
    assert_redirected_to signin_path
    assert_equal l(:oauth_invalid_provider), flash[:error]
  end

  def test_oauth_callback_escapes_error_message
    get "/oauth?oauth_provider=#{@keylock_provider.id}"
    state = URI.decode_www_form(URI.parse(response.location).query).to_h.fetch('state')
    OAuth2::Strategy::AuthCode.any_instance.stubs(:get_token).raises(StandardError, '<img src=x onerror=alert(1)>')

    get "/oauth2callback?state=#{state}&code=unused"
    assert_redirected_to signin_path
    follow_redirect!

    assert_select '#flash_error img', 0
    assert_select '#flash_error', text: /<img src=x onerror=alert\(1\)>/
  end

  def test_oauth_callback_csrf
    get '/oauth2callback'
    assert_response :unprocessable_content
  end

  def test_update_user_login
    with_settings plugin_redmine_oauth: { 'update_login' => '0' } do
      RedmineOauthController.update_user @jsmith, 'login', 'email@example.com', 'firstname', 'lastname'
      assert_equal 'jsmith', @jsmith.login
    end
    with_settings plugin_redmine_oauth: { 'update_login' => '1' } do
      RedmineOauthController.update_user @jsmith, 'login', 'email@example.com', 'firstname', 'lastname'
      assert_equal 'login', @jsmith.login
    end
  end

  def test_update_user_email
    with_settings plugin_redmine_oauth: { 'update_email' => '0' } do
      RedmineOauthController.update_user @jsmith, 'login', 'email@example.com', 'firstname', 'lastname'
      assert_equal 'jsmith@somenet.foo', @jsmith.mail
    end
    with_settings plugin_redmine_oauth: { 'update_email' => '1' } do
      RedmineOauthController.update_user @jsmith, 'login', 'email@example.com', 'firstname', 'lastname'
      assert_equal 'email@example.com', @jsmith.mail
    end
  end

  def test_update_firstname
    with_settings plugin_redmine_oauth: { 'update_firstname' => '0' } do
      RedmineOauthController.update_user @jsmith, 'login', 'email@example.com', 'firstname', 'lastname'
      assert_equal 'John', @jsmith.firstname
    end
    with_settings plugin_redmine_oauth: { 'update_firstname' => '1' } do
      RedmineOauthController.update_user @jsmith, 'login', 'email@example.com', 'firstname', 'lastname'
      assert_equal 'firstname', @jsmith.firstname
    end
  end

  def test_update_lastname
    with_settings plugin_redmine_oauth: { 'update_lastname' => '0' } do
      RedmineOauthController.update_user @jsmith, 'login', 'email@example.com', 'firstname', 'lastname'
      assert_equal 'Smith', @jsmith.lastname
    end
    with_settings plugin_redmine_oauth: { 'update_lastname' => '1' } do
      RedmineOauthController.update_user @jsmith, 'login', 'email@example.com', 'firstname', 'lastname'
      assert_equal 'lastname', @jsmith.lastname
    end
  end

  def test_get_firstname
    info = {
      'name' => 'John Smith'
    }
    assert_equal 'John', RedmineOauthController.get_firstname(info, @oauth_provider)
    info = {
      'name' => 'Jan de Jong'
    }
    assert_equal 'Jan', RedmineOauthController.get_firstname(info, @oauth_provider)
  end

  def test_get_lastname
    info = {
      'name' => 'John Smith'
    }
    assert_equal 'Smith', RedmineOauthController.get_lastname(info, @oauth_provider)
    info = {
      'name' => 'Jan de Jong'
    }
    assert_equal 'de Jong', RedmineOauthController.get_lastname(info, @oauth_provider)
  end

  def test_get_uid
    assert_equal 'abc', RedmineOauthController.get_uid({ 'sub' => 'abc' }, @keylock_provider)
    @keylock_provider.oauth_name = 'Azure AD'
    assert_equal 'oid-1', RedmineOauthController.get_uid({ 'oid' => 'oid-1', 'sub' => 'sub-1' }, @keylock_provider)
    @keylock_provider.oauth_name = 'GitHub'
    assert_equal '123', RedmineOauthController.get_uid({ 'id' => 123 }, @keylock_provider)
    assert_raises(StandardError) { RedmineOauthController.get_uid({ 'sub' => 'abc' }, @keylock_provider) }
  end

  def test_find_user_by_uid_linked_identity
    OauthIdentity.create! oauth_provider: @keylock_provider, user: @jsmith, uid: 'uid-1'
    assert_equal @jsmith, RedmineOauthController.find_user_by_uid('uid-1', 'changed@example.com', @keylock_provider)
  end

  def test_find_user_by_uid_auto_link
    @keylock_provider.auto_link_user = true
    assert_equal @jsmith, RedmineOauthController.find_user_by_uid('uid-1', 'JSmith@somenet.foo', @keylock_provider)
    # Unicode problem
    @jsmith.email_addresses << EmailAddress.new(address: 'mike@example.com')
    assert_not RedmineOauthController.find_user_by_uid('uid-1', "mi\u212Ae@example.com", @keylock_provider)
    @keylock_provider.auto_link_user = false
    assert_nil RedmineOauthController.find_user_by_uid('uid-1', 'jsmith@somenet.foo', @keylock_provider)
  end

  def test_find_user_by_uid_auto_link_already_linked
    OauthIdentity.create! oauth_provider: @keylock_provider, user: @jsmith, uid: 'uid-1'
    assert_nil RedmineOauthController.find_user_by_uid('uid-2', 'jsmith@somenet.foo', @keylock_provider)
  end

  def test_link_identity
    assert_difference 'OauthIdentity.count', +1 do
      RedmineOauthController.link_identity @jsmith, 'uid-1', @keylock_provider
      RedmineOauthController.link_identity @jsmith, 'uid-1', @keylock_provider
    end
    assert_no_difference 'OauthIdentity.count' do
      RedmineOauthController.link_identity @jsmith, nil, @keylock_provider
    end
  end

  def test_link_identity_rejects_a_stale_provider_namespace
    OauthProvider.find(@keylock_provider.id).update!(tenant_id: 'new-realm')

    assert_no_difference 'OauthIdentity.count' do
      assert_raises(StandardError) do
        RedmineOauthController.link_identity(@jsmith, 'stale-subject', @keylock_provider)
      end
    end
  end

  def test_user_matches
    assert RedmineOauthController.user_matches?(@jsmith, 'JSmith@somenet.foo', {}, @keylock_provider)
    assert_not RedmineOauthController.user_matches?(@jsmith, 'dlopper@somenet.foo', {}, @keylock_provider)
    @keylock_provider.identify_user_by = 'login'
    assert RedmineOauthController.user_matches?(@jsmith, nil, { 'login' => 'JSmith' }, @keylock_provider)
    assert_not RedmineOauthController.user_matches?(@jsmith, nil, { 'login' => 'dlopper' }, @keylock_provider)
    assert_not RedmineOauthController.user_matches?(@jsmith, nil, {}, @keylock_provider)
    @keylock_provider.identify_user_by = 'uid'
    OauthIdentity.create! oauth_provider: @keylock_provider, user: @jsmith, uid: 'uid-1'
    assert RedmineOauthController.user_matches?(@jsmith, nil, { 'sub' => 'uid-1' }, @keylock_provider)
    assert_not RedmineOauthController.user_matches?(@jsmith, nil, { 'sub' => 'uid-2' }, @keylock_provider)
    # Unicode problem
    @keylock_provider.identify_user_by = nil
    @jsmith.email_addresses << EmailAddress.new(address: 'mike@example.com')
    assert_not RedmineOauthController.user_matches?(@jsmith, "mi\u212Ae@example.com", {}, @keylock_provider)
  end

  def test_oauth_user
    assert_equal @jsmith, RedmineOauthController.find_oauth_user('JSmith@somenet.foo', nil, nil, @keylock_provider)
    # Unicode problem
    @jsmith.email_addresses << EmailAddress.new(address: 'mike@example.com')
    assert_not RedmineOauthController.find_oauth_user("mi\u212Ae@example.com", nil, nil, @keylock_provider)
  end

  def test_validate_hosted_domain
    google = OauthProvider.new(oauth_name: 'Google', url_parameters: 'prompt=select_account&hd=example.com')
    assert_nothing_raised { RedmineOauthController.validate_hosted_domain({ 'hd' => 'example.com' }, google) }
    assert_raises(StandardError) { RedmineOauthController.validate_hosted_domain({ 'hd' => 'evil.com' }, google) }
    # Personal accounts have no 'hd' claim
    assert_raises(StandardError) { RedmineOauthController.validate_hosted_domain({}, google) }
    google.url_parameters = 'hd=*'
    assert_nothing_raised { RedmineOauthController.validate_hosted_domain({ 'hd' => 'any.com' }, google) }
    assert_raises(StandardError) { RedmineOauthController.validate_hosted_domain({}, google) }
    google.url_parameters = 'xhd=example.com'
    assert_nothing_raised { RedmineOauthController.validate_hosted_domain({}, google) }
    google.url_parameters = nil
    assert_nothing_raised { RedmineOauthController.validate_hosted_domain({}, google) }
  end

  def test_validate_email_verified
    check = ->(info) { RedmineOauthController.validate_email_verified info, @keylock_provider }
    assert_nothing_raised { check.call('email_verified' => true) }
    assert_nothing_raised { check.call('email_verified' => 'true') }
    assert_nothing_raised { check.call({}) }
    assert_raises(StandardError) { check.call('email_verified' => false) }
    assert_raises(StandardError) { check.call('email_verified' => 'false') }
    @keylock_provider.email_verification_policy = 'require_verified'
    assert_nothing_raised { check.call('email_verified' => true) }
    assert_raises(StandardError) { check.call({}) }
    # GitHub does not send the claim, its public email is always verified
    @keylock_provider.oauth_name = 'GitHub'
    assert_nothing_raised { check.call({}) }
  end

  def test_oauth_callback_rejects_unverified_email
    oauth_login 'jsmith', 'email_verified' => false
    assert_redirected_to signin_path
    assert_equal ERB::Util.html_escape(l(:oauth_unverified_email)), flash[:error]
    assert_nil session[:user_id]
  end

  def test_oauth_callback_accepts_unverified_email_only_for_the_linked_account
    @keylock_provider.update! identify_user_by: 'uid', email_verification_policy: 'allow_linked_uid'
    @keylock_provider.oauth_identities.create!(uid: "uid-#{@jsmith.id}", user: @jsmith)
    original_email = @jsmith.mail

    with_settings plugin_redmine_oauth: { 'update_email' => '1', 'update_login' => '1' } do
      oauth_login 'jsmith', 'email_verified' => false, 'email' => 'unverified@example.com',
                            'preferred_username' => 'unverified@example.com'
    end

    assert_equal @jsmith.id, session[:user_id]
    assert_equal original_email, @jsmith.reload.mail
    assert_equal 'jsmith', @jsmith.login
  end

  def test_oauth_callback_requires_verified_email
    @keylock_provider.update! email_verification_policy: 'require_verified'
    oauth_login 'jsmith'
    assert_redirected_to signin_path
    assert_nil session[:user_id]

    oauth_login 'jsmith', 'email_verified' => true
    assert_equal @jsmith.id, session[:user_id]
  end

  def test_oauth_callback_accepts_unverified_email_for_an_existing_managed_login
    @keylock_provider.update! identify_user_by: 'login', email_verification_policy: 'allow_managed_login'
    original_email = @jsmith.mail

    with_settings plugin_redmine_oauth: { 'update_email' => '1', 'update_login' => '1' } do
      oauth_login 'jsmith', 'email_verified' => false, 'preferred_username' => 'JSmith',
                            'email' => 'unverified@example.com'
    end

    assert_equal @jsmith.id, session[:user_id]
    assert_equal 'jsmith', @jsmith.reload.login
    assert_equal original_email, @jsmith.mail
  end

  def test_oauth_callback_accepts_missing_verification_for_an_existing_managed_login
    @keylock_provider.update! identify_user_by: 'login', email_verification_policy: 'allow_managed_login'

    oauth_login 'jsmith'

    assert_equal @jsmith.id, session[:user_id]
  end

  def test_oauth_callback_never_uses_email_or_uid_as_fallback_for_managed_login
    @keylock_provider.update! identify_user_by: 'login', email_verification_policy: 'allow_managed_login',
                              auto_link_user: true
    @keylock_provider.oauth_identities.create!(uid: "uid-#{@jsmith.id}", user: @jsmith)
    User.find_by!(login: 'dlopper').update!(login: @jsmith.mail)

    with_settings plugin_redmine_oauth: { 'self_registration' => '3' } do
      assert_no_difference ['User.count', 'OauthIdentity.count'] do
        [nil, 'unknown-login', @jsmith.mail].each do |claim|
          oauth_login 'jsmith', 'email_verified' => false, 'preferred_username' => claim, 'unique_name' => 'jsmith'
          assert_redirected_to signin_path
          assert_nil session[:user_id]
        end
      end
    end
  end

  def test_oauth_callback_rejects_a_locked_managed_login
    @keylock_provider.update! identify_user_by: 'login', email_verification_policy: 'allow_managed_login'
    @jsmith.update!(status: User::STATUS_LOCKED)

    oauth_login 'jsmith', 'email_verified' => 'false'

    assert_redirected_to signin_path
    assert_nil session[:user_id]
  end

  def test_oauth_callback_rejects_malformed_email_verification_for_a_managed_login
    @keylock_provider.update! identify_user_by: 'login', email_verification_policy: 'allow_managed_login'

    oauth_login 'jsmith', 'email_verified' => []

    assert_redirected_to signin_path
    assert_nil session[:user_id]
  end

  def test_oauth_callback_accepts_a_missing_email_verification_claim_for_linked_uid
    @keylock_provider.update! identify_user_by: 'uid', email_verification_policy: 'allow_linked_uid'
    @keylock_provider.oauth_identities.create!(uid: "uid-#{@jsmith.id}", user: @jsmith)

    oauth_login 'jsmith'

    assert_equal @jsmith.id, session[:user_id]
  end

  def test_oauth_callback_does_not_link_or_register_with_unverified_email
    @keylock_provider.update! identify_user_by: 'uid', email_verification_policy: 'allow_linked_uid',
                              auto_link_user: true
    @jsmith.oauth_identities.create!(oauth_provider: @invalid_provider, uid: "uid-#{@jsmith.id}")

    with_settings plugin_redmine_oauth: { 'self_registration' => '3' } do
      assert_no_difference ['User.count', 'OauthIdentity.count'] do
        oauth_login 'jsmith', 'email_verified' => false
        assert_redirected_to signin_path
        assert_nil session[:user_id]

        oauth_login 'jsmith', 'email_verified' => false, 'email' => 'new@example.com',
                              'preferred_username' => 'new-user'
        assert_redirected_to signin_path
        assert_nil session[:user_id]
      end
    end
  end

  def test_oauth_callback_rejects_an_unverified_linked_account_that_is_locked
    @keylock_provider.update! identify_user_by: 'uid', email_verification_policy: 'allow_linked_uid'
    @keylock_provider.oauth_identities.create!(uid: "uid-#{@jsmith.id}", user: @jsmith)
    @jsmith.update!(status: User::STATUS_LOCKED)

    oauth_login 'jsmith', 'email_verified' => false

    assert_redirected_to signin_path
    assert_nil session[:user_id]
  end

  def test_validate_audience
    assert_nothing_raised { RedmineOauthController.validate_audience 'example-client', @keylock_provider }
    assert_nothing_raised { RedmineOauthController.validate_audience %w[other example-client], @keylock_provider }
    assert_raises(StandardError) { RedmineOauthController.validate_audience 'other', @keylock_provider }
    assert_raises(StandardError) { RedmineOauthController.validate_audience nil, @keylock_provider }
  end

  def test_oauth_callback_rejects_token_for_another_client
    oauth_login 'jsmith', 'azp' => 'other-client'
    assert_redirected_to signin_path
    assert_nil session[:user_id]
  end

  def test_admin_role
    @keylock_provider.update! validate_user_roles: 'roles'
    oauth_login 'jsmith', 'roles' => %w[user admin]
    assert_equal @jsmith.id, session[:user_id]
    assert @jsmith.reload.admin?
  end

  def test_admin_role_key_is_not_a_regexp
    @keylock_provider.update! validate_user_roles: 'realm_access.roles'
    oauth_login 'jsmith', 'realm_access' => { 'roles' => ['user'] }, 'realm_accessXroles' => 'admin'
    assert_equal @jsmith.id, session[:user_id]
    assert_not @jsmith.reload.admin?
  end

  def test_locked_user_gets_no_admin_role
    @keylock_provider.update! validate_user_roles: 'roles'
    @jsmith.lock!
    oauth_login 'jsmith', 'roles' => %w[user admin]
    assert_redirected_to signin_path
    assert_nil session[:user_id]
    assert_not @jsmith.reload.admin?
  end

  def test_registered_user_gets_no_admin_role
    @keylock_provider.update! validate_user_roles: 'roles'
    @jsmith.register!
    oauth_login 'jsmith', 'roles' => %w[user admin]
    assert_nil session[:user_id]
    assert_not @jsmith.reload.admin?
  end

  def test_oauth_autologin_cookie
    with_settings plugin_redmine_oauth: { 'oauth_login' => '1' } do
      oauth_login 'jsmith', {}, oauth_autologin: '1'
    end
    assert_equal @jsmith.id, session[:user_id]
    assert_equal @keylock_provider.id.to_s, cookies[:oauth_autologin]
  end

  def test_identities_deleted_with_user
    OauthIdentity.create! oauth_provider: @keylock_provider, user: @jsmith, uid: 'uid-1'
    assert_difference 'OauthIdentity.count', -1 do
      @jsmith.destroy
    end
  end

  def test_decode_role_value_percent_decodes_but_keeps_plus
    assert_equal 'dev team', OauthProvider.decode_role_value('dev%20team')
    assert_equal 'dev team', OauthProvider.decode_role_value('dev team')
    assert_equal 'a+b', OauthProvider.decode_role_value('a+b')
    assert_equal 'role:admin', OauthProvider.decode_role_value('role%3Aadmin')
  end

  def test_parse_role_list_comma_and_newline
    list = OauthProvider.parse_role_list('role:viewer, role:admin', default: 'user')
    assert_equal 2, list.size
    assert_includes list, 'role:viewer'
    list = OauthProvider.parse_role_list("one\n two%20two \n", default: 'user')
    assert_equal ['one', 'two two'], list
    assert_equal ['user'], OauthProvider.parse_role_list('', default: 'user')
  end

  def test_extract_roles_flattens_and_decodes
    @oauth_provider.validate_user_roles = 'roles'
    @oauth_provider.login_role_name = 'role:viewer'
    @oauth_provider.admin_role_name = 'role:admin'
    user_info = {
      'roles.0' => 'role:viewer',
      'roles.1' => 'role:admin',
      'roles.2' => 'group:developers',
      'email' => 'someone@example.com'
    }
    roles = @oauth_provider.extract_roles(user_info)
    assert_equal 3, roles.size
    assert @oauth_provider.role_grants_login?(roles)
    assert @oauth_provider.role_grants_admin?(roles)
    leftover = roles - @oauth_provider.reserved_role_values
    assert_equal ['group:developers'], leftover
  end

  def test_encoded_claim_matches_decoded_login_role
    @oauth_provider.validate_user_roles = 'roles'
    @oauth_provider.login_role_name = 'group:dev team'
    @oauth_provider.admin_role_name = 'role:admin'
    roles = @oauth_provider.extract_roles('roles.0' => 'group:dev%20team')
    assert @oauth_provider.role_grants_login?(roles)
    assert_not @oauth_provider.role_grants_admin?(roles)
  end

  def test_extract_roles_denies_without_login_or_admin_value
    @oauth_provider.validate_user_roles = 'roles'
    @oauth_provider.login_role_name = 'role:viewer'
    @oauth_provider.admin_role_name = 'role:admin'
    roles = @oauth_provider.extract_roles('roles.0' => 'group:developers')
    assert_not @oauth_provider.role_grants_login?(roles)
    assert_not @oauth_provider.role_grants_admin?(roles)
  end

  def test_role_grants_are_case_insensitive_like_groups
    @oauth_provider.login_role_name = 'Role:Viewer'
    @oauth_provider.admin_role_name = 'Role:Admin'
    roles = [' role:viewer ', 'ROLE:ADMIN']
    assert @oauth_provider.role_grants_login?(roles)
    assert @oauth_provider.role_grants_admin?(roles)
    assert_empty @oauth_provider.group_role_names(roles)
  end

  def test_default_user_admin_literals_still_work
    @oauth_provider.validate_user_roles = 'roles'
    @oauth_provider.login_role_name = nil
    @oauth_provider.admin_role_name = nil
    roles = @oauth_provider.extract_roles('roles.0' => 'user', 'roles.1' => 'admin')
    assert @oauth_provider.role_grants_login?(roles)
    assert @oauth_provider.role_grants_admin?(roles)
    assert_equal [], roles - @oauth_provider.reserved_role_values
  end

  def test_matching_groups_uses_values_decoded_at_ingestion
    group = Group.create!(lastname: 'dev team')
    @oauth_provider.validate_user_roles = 'roles'
    roles = @oauth_provider.extract_roles('roles.0' => 'dev%20team', 'roles.1' => 'missing')
    matched = @oauth_provider.matching_groups(roles)
    assert_equal [group.id], matched.map(&:id)
  ensure
    group&.destroy
  end

  def test_matching_groups_strips_and_ignores_case
    group = Group.create!(lastname: 'Dev Team')
    matched = @oauth_provider.matching_groups(['  dev team  '])
    assert_equal [group.id], matched.map(&:id)
  ensure
    group&.destroy
  end

  def test_sync_groups_does_not_create_case_variant_or_excluded_case
    @oauth_provider.create_missing_groups = true
    @oauth_provider.group_exclude_list = 'Keep Out'
    existing = Group.create!(lastname: 'Faculty')
    assert_no_difference 'Group.count' do
      matched = @oauth_provider.sync_groups([' faculty ', 'keep out'])
      assert_equal [existing.id], matched.map(&:id)
    end
  ensure
    existing&.destroy
  end

  def test_sync_groups_does_not_create_unless_enabled
    assert_no_difference 'Group.count' do
      matched = @oauth_provider.sync_groups(['brand new group'])
      assert_empty matched
    end
  end

  def test_sync_groups_creates_missing_and_skips_exclude_list
    @oauth_provider.create_missing_groups = true
    @oauth_provider.group_exclude_list = "keep%20out\nalready here"
    existing = Group.create!(lastname: 'already here')
    created = nil
    assert_difference 'Group.count', +1 do
      matched = @oauth_provider.sync_groups(['new faculty', 'keep out', 'already here'])
      assert_includes matched.map(&:lastname), 'new faculty'
      assert_includes matched.map(&:id), existing.id
      assert_not_includes matched.map(&:lastname), 'keep out'
      created = matched.detect { |group| group.lastname == 'new faculty' }
    end
  ensure
    created&.destroy
    existing&.destroy
  end

  def test_sync_groups_skips_names_longer_than_redmine_limit
    @oauth_provider.create_missing_groups = true
    long_name = 'g' * 256
    assert_no_difference 'Group.count' do
      assert_empty @oauth_provider.sync_groups([long_name])
    end
  end

  def test_percent_encoded_claim_is_decoded_once
    assert_equal '100%20team', OauthProvider.decode_role_value('100%2520team')
    assert_equal '100%20team', OauthProvider.group_name_key('100%20team')

    @oauth_provider.validate_user_roles = 'roles'
    @oauth_provider.login_role_name = 'user'
    @oauth_provider.admin_role_name = 'admin'
    @oauth_provider.create_missing_groups = true
    @oauth_provider.group_exclude_list = '100%2520team'
    roles = @oauth_provider.extract_roles('roles.0' => '100%2520team')
    assert_equal ['100%20team'], roles
    assert_no_difference 'Group.count' do
      assert_empty @oauth_provider.sync_groups(@oauth_provider.group_role_names(roles))
    end

    @oauth_provider.group_exclude_list = ''
    created = nil
    assert_difference 'Group.count', +1 do
      matched = @oauth_provider.sync_groups(roles)
      assert_equal ['100%20team'], matched.map(&:lastname)
      created = matched.first
    end
    assert_equal [created.id], @oauth_provider.matching_groups(['100%20team']).map(&:id)
    assert_empty @oauth_provider.matching_groups(['100%2520team'])
    assert_empty @oauth_provider.matching_groups(['100 team'])
  ensure
    created&.destroy
  end
end
