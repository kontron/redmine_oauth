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

require File.expand_path('../integration_test', __dir__)

# Custom login/admin role names, group role mapping and creation of missing groups
class OauthProviderRolesTest < ActiveSupport::TestCase
  def setup
    super
    @provider = OauthProvider.new(oauth_name: 'Keycloak', custom_name: 'Roles unit test', site: 'https://example.com/sso',
                                  client_id: 'example-client', client_secret: 'florp-burp-durk', tenant_id: 'redmine',
                                  validate_user_roles: 'resource_access.redmine.roles')
  end

  # decode_role_value

  def test_decode_role_value_percent_sequences
    assert_equal 'New Team', decode('New%20Team')
    assert_equal 'a,b', decode('a%2Cb')
    assert_equal 'a+b', decode('a%2Bb')
    assert_equal 'a%b', decode('a%25b')
  end

  def test_decode_role_value_keeps_plus
    assert_equal 'urn:example:group:a+b', decode('urn:example:group:a+b')
    assert_equal 'a + b', decode('a%20+%20b')
  end

  def test_decode_role_value_decodes_once
    assert_equal '100%20team', decode('100%2520team')
    assert_equal '%2C', decode('%252C')
  end

  def test_decode_role_value_malformed_sequences_kept
    assert_equal '100%', decode('100%')
    assert_equal '%ZZ', decode('%ZZ')
    assert_equal '%2', decode('%2')
    assert_equal '%%20', decode('%%2520')
  end

  def test_decode_role_value_lower_case_hex
    assert_equal 'a,b', decode('a%2cb')
  end

  def test_decode_role_value_utf8
    value = decode('Pr%C3%A1vn%C3%AD%20t%C3%BDm')

    assert_equal 'Právní tým', value
    assert_equal Encoding::UTF_8, value.encoding
    assert_predicate value, :valid_encoding?
    assert_equal 'Právní tým', decode('Právní tým')
  end

  def test_decode_role_value_invalid_utf8_is_replaced
    value = decode('bad%FFbyte')

    assert_predicate value, :valid_encoding?
    assert value.start_with?('bad')
    assert value.end_with?('byte')
    assert_not_includes value, '%FF'
  end

  def test_decode_role_value_nil_blank_and_non_string
    assert_equal '', decode(nil)
    assert_equal '', decode('')
    assert_equal '   ', decode('   ')
    assert_equal '42', decode(42)
    assert_equal 'role', decode(:role)
  end

  def test_decode_role_value_does_not_modify_frozen_input
    input = 'a%20b'

    assert_equal 'a b', decode(input)
    assert_equal 'a%20b', input
  end

  # parse_role_list

  def test_parse_role_list_separators
    assert_equal %w[a b c], OauthProvider.parse_role_list('a,b,c')
    assert_equal %w[a b c], OauthProvider.parse_role_list("a\nb\nc")
    assert_equal %w[a b c], OauthProvider.parse_role_list("a\r\nb\r\nc\r\n")
    assert_equal %w[a b c d], OauthProvider.parse_role_list("a, b\nc,\r\nd")
  end

  def test_parse_role_list_strips_and_ignores_blank_entries
    assert_equal ['a', 'b c'], OauthProvider.parse_role_list(" a ,, \n\n  b c  , ,")
  end

  def test_parse_role_list_decodes_entries
    assert_equal ['a,b', 'c'], OauthProvider.parse_role_list('a%2Cb,c')
    assert_equal ['New Team', 'urn:x:a+b'], OauthProvider.parse_role_list("New%20Team\nurn:x:a+b")
    assert_equal ["a\nb"], OauthProvider.parse_role_list('a%0Ab')
  end

  def test_parse_role_list_keeps_order_and_duplicates
    assert_equal %w[b a b], OauthProvider.parse_role_list('b,a,b')
  end

  def test_parse_role_list_blank_input
    assert_equal [], OauthProvider.parse_role_list(nil)
    assert_equal [], OauthProvider.parse_role_list('')
    assert_equal [], OauthProvider.parse_role_list(" , \n ,")
    assert_equal ['user'], OauthProvider.parse_role_list(nil, default: 'user')
    assert_equal ['user'], OauthProvider.parse_role_list(' , ', default: 'user')
    assert_equal ['x'], OauthProvider.parse_role_list('x', default: 'user')
  end

  # login_role_values / admin_role_values

  def test_role_values_defaults
    [nil, '', '   ', ' , ', "\n,\r\n"].each do |raw|
      @provider.login_role_name = raw
      @provider.admin_role_name = raw

      assert_equal ['user'], @provider.login_role_values, raw.inspect
      assert_equal ['admin'], @provider.admin_role_values, raw.inspect
    end
  end

  def test_role_values_custom_lists
    @provider.login_role_name = "viewer, urn:example:redmine%20user\nurn:example:a+b"
    @provider.admin_role_name = 'Root%2CAdmin,superuser'

    assert_equal ['viewer', 'urn:example:redmine user', 'urn:example:a+b'], @provider.login_role_values
    assert_equal ['Root,Admin', 'superuser'], @provider.admin_role_values
    assert_equal ['viewer', 'urn:example:redmine user', 'urn:example:a+b', 'Root,Admin', 'superuser'],
                 @provider.reserved_role_values
  end

  def test_reserved_role_values_union
    @provider.login_role_name = 'staff,admin'

    assert_equal %w[staff admin], @provider.reserved_role_values
  end

  # excluded_group_values / create_missing_groups_enabled?

  def test_group_settings_defaults
    assert_equal [], @provider.excluded_group_values
    assert_not @provider.create_missing_groups_enabled?
    assert_equal false, OauthProvider.new.create_missing_groups
  end

  def test_create_missing_groups_default_persisted_not_null
    assert @provider.save, @provider.errors.full_messages.inspect
    @provider.reload

    assert_equal false, @provider.create_missing_groups
    assert_not @provider.create_missing_groups_enabled?
  end

  def test_excluded_group_values_parsed
    @provider.group_exclude_list = " Staff ,urn:x:a+b\r\nNew%20Team,,"

    assert_equal ['Staff', 'urn:x:a+b', 'New Team'], @provider.excluded_group_values
  end

  def test_create_missing_groups_enabled
    @provider.create_missing_groups = true

    assert_predicate @provider, :create_missing_groups_enabled?
  end

  def test_update_from_parameters_casts_create_missing_groups
    params = { 'oauth_name' => 'Keycloak', 'custom_name' => 'Roles unit test', 'client_id' => 'c',
               'site' => 'https://example.com/sso', 'login_role_name' => 'viewer', 'admin_role_name' => 'root',
               'group_exclude_list' => 'staff' }
    { '1' => true, 'true' => true, '0' => false, '' => false, nil => false }.each do |value, expected|
      @provider.update_from_parameters params.merge('create_missing_groups' => value)

      assert_equal expected, @provider.create_missing_groups, value.inspect
    end
    assert_equal ['viewer'], @provider.login_role_values
    assert_equal ['root'], @provider.admin_role_values
    assert_equal ['staff'], @provider.excluded_group_values
  end

  # Validations

  def test_valid_role_lists
    assert_predicate @provider, :valid?, @provider.errors.full_messages.inspect
    @provider.login_role_name = "viewer\nurn:x:a+b"
    @provider.admin_role_name = 'root'
    @provider.group_exclude_list = 'staff'

    assert_predicate @provider, :valid?
  end

  def test_role_value_length_boundary
    %i[login_role_name admin_role_name group_exclude_list].each do |attr|
      provider = @provider.dup
      provider.send :"#{attr}=", 'a' * 1024

      assert_predicate provider, :valid?, attr
      provider.send :"#{attr}=", 'a' * 1025

      assert_not provider.valid?, attr
      assert_includes provider.errors[:base], too_long_message, attr
    end
  end

  def test_role_value_length_counts_bytes
    @provider.login_role_name = 'á' * 512 # 1024 bytes

    assert_predicate @provider, :valid?
    @provider.login_role_name = 'á' * 513 # 513 characters, 1026 bytes

    assert_not @provider.valid?
    assert_includes @provider.errors[:base], too_long_message
  end

  def test_role_value_length_after_decoding_and_stripping
    @provider.admin_role_name = "  #{'%41' * 1024}  " # decodes to 1024 bytes

    assert_predicate @provider, :valid?
    @provider.admin_role_name = '%41' * 1025

    assert_not @provider.valid?
  end

  def test_role_value_length_checked_per_value
    @provider.group_exclude_list = (['a' * 1000] * 5).join(',')

    assert_predicate @provider, :valid?
    @provider.group_exclude_list = "ok,#{'b' * 1025},fine"

    assert_not @provider.valid?
    assert_includes @provider.errors[:base], too_long_message
  end

  def test_role_value_error_for_any_too_long_value
    @provider.login_role_name = 'x' * 1025
    @provider.admin_role_name = 'y' * 1025

    assert_not @provider.valid?
    assert_includes @provider.errors[:base], too_long_message
    @provider.login_role_name = 'x'

    assert_not @provider.valid?
    @provider.admin_role_name = 'y'

    assert_predicate @provider, :valid?
  end

  # extract_roles

  def test_extract_roles_array
    info = flatten('resource_access' => { 'redmine' => { 'roles' => ['user', 'New%20Team', 'urn:x:a+b'] } })

    assert_equal ['user', 'New Team', 'urn:x:a+b'], @provider.extract_roles(info)
  end

  def test_extract_roles_scalar
    info = flatten('resource_access' => { 'redmine' => { 'roles' => 'admin' } })

    assert_equal ['admin'], @provider.extract_roles(info)
  end

  def test_extract_roles_missing_key
    assert_equal [], @provider.extract_roles(flatten('resource_access' => { 'other' => { 'roles' => ['user'] } }))
    assert_equal [], @provider.extract_roles({})
    assert_equal [], @provider.extract_roles(nil)
  end

  def test_extract_roles_blank_key
    info = { 'roles' => 'user' }
    [nil, '', '   '].each do |key|
      @provider.validate_user_roles = key

      assert_equal [], @provider.extract_roles(info), key.inspect
    end
  end

  def test_extract_roles_key_is_stripped_and_exact
    @provider.validate_user_roles = ' roles '
    info = { 'roles.0' => 'user', 'roles.1' => 'dev', 'roles_extra' => 'x', 'roles.a' => 'y', 'xroles' => 'z',
             'roles.0.name' => 'w' }

    assert_equal %w[user dev], @provider.extract_roles(info)
  end

  def test_extract_roles_key_regexp_characters_escaped
    @provider.validate_user_roles = 'a.b'

    assert_equal ['ok'], @provider.extract_roles('a.b' => 'ok', 'aXb' => 'nok')
  end

  def test_extract_roles_non_string_values
    @provider.validate_user_roles = 'roles'

    assert_equal ['42', 'true', ''], @provider.extract_roles('roles.0' => 42, 'roles.1' => true, 'roles.2' => nil)
  end

  def test_extract_roles_decodes_once
    @provider.validate_user_roles = 'roles'

    assert_equal ['100%20team', '%2C', 'a+b'],
                 @provider.extract_roles('roles.0' => '100%2520team', 'roles.1' => '%252C', 'roles.2' => 'a+b')
  end

  # role_grants_login? / role_grants_admin?

  def test_role_grants_defaults
    assert @provider.role_grants_login?(['user'])
    assert_not @provider.role_grants_admin?(['user'])
    assert @provider.role_grants_login?(['admin'])
    assert @provider.role_grants_admin?(['admin'])
  end

  def test_role_grants_case_insensitive_and_stripped
    assert @provider.role_grants_login?(['User'])
    assert @provider.role_grants_login?(['  USER '])
    assert @provider.role_grants_admin?(['  ADMIN  '])
  end

  def test_role_grants_nothing
    [[], nil, ['developer'], [''], ['   '], ['users'], ['administrator']].each do |roles|
      assert_not @provider.role_grants_login?(roles), roles.inspect
      assert_not @provider.role_grants_admin?(roles), roles.inspect
    end
  end

  def test_role_grants_custom_lists
    @provider.login_role_name = "urn:example:redmine%20user\nurn:example:a+b"
    @provider.admin_role_name = 'urn:example:Redmine%2CAdmin'

    assert @provider.role_grants_login?(['urn:example:redmine user'])
    assert @provider.role_grants_login?(['urn:example:A+B'])
    assert_not @provider.role_grants_login?(['urn:example:a b'])
    assert_not @provider.role_grants_login?(['user'])
    assert_not @provider.role_grants_admin?(['admin'])
    assert @provider.role_grants_admin?([' URN:EXAMPLE:redmine,admin '])
    assert @provider.role_grants_login?(['urn:example:redmine,admin'])
  end

  def test_admin_role_grants_login_without_login_role
    @provider.login_role_name = 'viewer'
    @provider.admin_role_name = 'root'

    assert @provider.role_grants_login?(['root'])
    assert @provider.role_grants_admin?(['root'])
    assert @provider.role_grants_login?(['viewer'])
    assert_not @provider.role_grants_admin?(['viewer'])
  end

  def test_role_grants_from_extracted_claims
    @provider.login_role_name = 'urn:geant:example.org:group:redmine+users'
    @provider.validate_user_roles = 'eduperson_entitlement'
    info = flatten('eduperson_entitlement' => ['urn:geant:example.org:group:Redmine%2Busers'])

    assert @provider.role_grants_login?(@provider.extract_roles(info))
  end

  # group_role_names

  def test_group_role_names_excludes_default_reserved
    assert_equal %w[developer], @provider.group_role_names(['user', ' Admin ', 'developer', 'USER'])
    assert_equal [], @provider.group_role_names(nil)
  end

  def test_group_role_names_custom_reserved
    @provider.login_role_name = 'Viewer,New%20Team'
    @provider.admin_role_name = 'root'

    assert_equal %w[user admin developer],
                 @provider.group_role_names(['viewer', ' VIEWER ', 'new team', 'ROOT', 'user', 'admin', 'developer'])
  end

  # matching_groups

  def test_matching_groups_case_insensitive_and_stripped
    devs = Group.create!(lastname: 'Devs')
    qa = Group.create!(lastname: 'QA Team')

    assert_equal [devs], @provider.matching_groups(['devs'])
    assert_equal [devs, qa].map(&:id).sort, @provider.matching_groups(['  DEVS ', 'qa team', 'missing']).map(&:id).sort
  end

  def test_matching_groups_empty
    assert_equal [], @provider.matching_groups([])
    assert_equal [], @provider.matching_groups(nil)
    assert_equal [], @provider.matching_groups(['', '  ', nil])
    assert_equal [], @provider.matching_groups(['missing group'])
  end

  def test_matching_groups_special_characters
    names = ['100% team', 'a_b', "O'Brien", 'back\\slash', 'urn:x:a+b']
    groups = names.map { |name| Group.create!(lastname: name) }
    Group.create!(lastname: '100x team')
    Group.create!(lastname: 'aXb')

    names.zip(groups).each do |name, group|
      assert_equal [group], @provider.matching_groups([name.upcase]), name
    end
    assert_equal [], @provider.matching_groups(['%'])
    assert_equal [], @provider.matching_groups(['_'])
  end

  def test_matching_groups_unicode
    group = Group.create!(lastname: 'Právní tým')

    assert_equal [group], @provider.matching_groups([' Právní tým '])
    assert_equal [group], @provider.matching_groups(['PRáVNí TýM']) # ASCII case only - SQLite LOWER() is ASCII only
  end

  def test_matching_groups_ignores_builtin_groups
    builtin = [GroupAnonymous.load_instance, GroupNonMember.load_instance]
    found = @provider.matching_groups(builtin.map(&:lastname) + builtin.map(&:name))

    assert_empty found.map(&:id) & builtin.map(&:id)
  end

  # sync_groups

  def test_sync_groups_without_creation
    devs = Group.create!(lastname: 'Devs')

    assert_no_difference 'Group.count' do
      assert_equal [devs], @provider.sync_groups(%w[devs missing])
    end
  end

  def test_sync_groups_creates_missing
    @provider.create_missing_groups = true
    devs = Group.create!(lastname: 'Devs')
    groups = nil

    assert_difference 'Group.count', 2 do
      groups = @provider.sync_groups(['devs', ' New Team ', 'urn:x:a+b'])
    end
    assert_equal ['Devs', 'New Team', 'urn:x:a+b'], groups.map(&:lastname)
    assert_equal devs, groups.first
    assert groups.all?(&:persisted?)
  end

  def test_sync_groups_is_idempotent
    @provider.create_missing_groups = true
    first = @provider.sync_groups(%w[alpha beta])

    assert_no_difference 'Group.count' do
      assert_equal first.map(&:id).sort, @provider.sync_groups(%w[ALPHA Beta]).map(&:id).sort
    end
  end

  def test_sync_groups_exclude_list
    @provider.create_missing_groups = true
    @provider.group_exclude_list = " STAFF \nNew%20Team,urn:x:a+b"
    staff = Group.create!(lastname: 'Staff')
    groups = nil

    assert_difference 'Group.count', 1 do
      groups = @provider.sync_groups(['staff', 'new team', 'URN:X:A+B', 'devs'])
    end
    assert_equal %w[Staff devs], groups.map(&:lastname)
    assert_equal staff, groups.first
  end

  def test_sync_groups_name_length
    @provider.create_missing_groups = true
    exact = 'g' * 255
    groups = nil

    assert_difference 'Group.count', 1 do
      groups = @provider.sync_groups([exact, 'h' * 256, 'á' * 256])
    end
    assert_equal [exact], groups.map(&:lastname)
  end

  def test_sync_groups_case_and_whitespace_duplicates
    @provider.create_missing_groups = true
    groups = nil

    assert_difference 'Group.count', 1 do
      groups = @provider.sync_groups(['DevOps', ' devops ', 'DEVOPS'])
    end
    assert_equal ['DevOps'], groups.map(&:lastname)
  end

  def test_sync_groups_blank_names
    @provider.create_missing_groups = true

    assert_no_difference 'Group.count' do
      assert_equal [], @provider.sync_groups(['', '   ', nil])
      assert_equal [], @provider.sync_groups(nil)
      assert_equal [], @provider.sync_groups([])
    end
  end

  def test_sync_groups_never_returns_builtin_groups
    @provider.create_missing_groups = true
    builtin = GroupAnonymous.load_instance
    groups = @provider.sync_groups([builtin.lastname, builtin.name])

    assert(groups.none? { |group| group.builtin_type.present? })
  end

  def test_sync_groups_full_flow_from_claims
    @provider.create_missing_groups = true
    @provider.login_role_name = 'viewer'
    @provider.group_exclude_list = 'secret'
    existing = Group.create!(lastname: 'Developers')
    info = flatten('resource_access' => { 'redmine' => { 'roles' =>
      ['Viewer', 'developers', 'admin', 'user', 'Secret', 'New%20Team'] } })
    roles = @provider.extract_roles(info)

    assert @provider.role_grants_login?(roles)
    assert @provider.role_grants_admin?(roles)
    groups = @provider.sync_groups(@provider.group_role_names(roles))

    assert_equal ['Developers', 'user', 'New Team'], groups.map(&:lastname)
    assert_equal existing, groups.first
  end

  private

  def decode(value)
    OauthProvider.decode_role_value value
  end

  def flatten(data)
    DataFlattener.flatten_recursive(data, separator: '.', parent_key: [], result: {})
  end

  def too_long_message
    I18n.t(:error_oauth_role_value_too_long, max: OauthProvider::ROLE_VALUE_MAX_LENGTH)
  end
end
