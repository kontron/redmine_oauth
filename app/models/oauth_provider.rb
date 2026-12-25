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

# OauthProvider model class
class OauthProvider < ApplicationRecord
  has_many :oauth_identities, dependent: :delete_all

  validates :oauth_name, presence: true
  validates :site, format: { without: /\.ru\b/ }, length: { maximum: 256 }
  validates :client_id, presence: true, length: { maximum: 256 }
  validates :client_secret, presence: true, length: { maximum: 128 } # Must be longer due to an optional cyphering
  validates :tenant_id, length: { maximum: 40 }
  validates :custom_name, presence: true, uniqueness: true, length: { maximum: 30 }
  validates :custom_auth_endpoint, length: { maximum: 256 }
  validates :custom_auth_endpoint, presence: true, if: proc { |p| p.custom_name == 'Custom' }
  validates :custom_token_endpoint, length: { maximum: 256 }
  validates :custom_token_endpoint, presence: true, if: proc { |p| p.custom_name == 'Custom' }
  validates :custom_profile_endpoint, length: { maximum: 256 }
  validates :custom_scope, length: { maximum: 256 }
  validates :custom_uid_field, length: { maximum: 40 }
  validates :custom_email_field, length: { maximum: 40 }
  validates :custom_firstname_field, length: { maximum: 30 }
  validates :custom_lastname_field, length: { maximum: 30 }
  validates :custom_logout_endpoint, length: { maximum: 80 }
  validates :validate_user_roles, length: { maximum: 40 }
  validates :url_parameters, length: { maximum: 128 }, if: proc { has_attribute?(:url_parameters) }
  validates :button_text, length: { maximum: 40 }, if: proc { has_attribute?(:button_text) }
  validates :button_color, format: { with: /\A#\h{6}\z/ }, allow_blank: true

  # Providers sending the OIDC 'email_verified' claim
  EMAIL_VERIFIED_CLAIM_PROVIDERS = %w[Google Keycloak Okta Custom].freeze

  EMAIL_VERIFICATION_POLICIES = %w[require_verified reject_unverified allow_linked_uid allow_managed_login].freeze
  MANAGED_LOGIN_PROVIDERS = %w[Keycloak].freeze
  UID_NAMESPACE_ATTRIBUTES = %i[oauth_name site tenant_id client_id
                                custom_auth_endpoint custom_token_endpoint custom_profile_endpoint].freeze

  # The historical provider import runs before this column exists.
  validates :email_verification_policy, inclusion: { in: EMAIL_VERIFICATION_POLICIES },
                                        if: :email_verification_policy_column?
  validate :validate_restricted_email_policy, if: :email_verification_policy_column?
  validate :validate_uid_namespace, on: :update, if: :email_verification_policy_column?
  after_save :reset_other_imap_providers, if: -> { imap? && email_verification_policy_column? }

  # HTML tags allowed in the login button's text
  BUTTON_TEXT_TAGS = %w[b i u em strong span br].freeze

  scope :sorted, -> { order(:position) }

  # Preserve readable login text on administrator-configured brand colors.
  def button_font_color
    color = button_color.to_s.delete_prefix('#')
    return 'currentColor' unless color.match?(/\A[0-9a-f]{6}\z/i)

    red, green, blue = color.scan(/../).map { |component| component.hex / 255.0 }
    luminance = (0.2126 * red) + (0.7152 * green) + (0.0722 * blue)
    luminance > 0.5 ? '#000000' : '#FFFFFF'
  end

  # Login button's text, HTML formatting restricted to BUTTON_TEXT_TAGS
  def button_label
    text = button_text.presence ||
           ::I18n.t(:oauth_login_via, oauth: ERB::Util.html_escape(custom_name.presence || oauth_name))
    ActionController::Base.helpers.sanitize text, tags: BUTTON_TEXT_TAGS, attributes: %w[class]
  end

  validate :validate_role_name_lists, if: proc { has_attribute?(:login_role_name) }

  ROLE_VALUE_MAX_LENGTH = 1024
  GROUP_NAME_MAX_LENGTH = 255
  DEFAULT_LOGIN_ROLE = 'user'
  DEFAULT_ADMIN_ROLE = 'admin'

  # Percent-decode a claim or setting value. '+' is left alone (URN-safe).
  def self.decode_role_value(value)
    decoded = value.to_s.gsub(/%([0-9A-Fa-f]{2})/) { [Regexp.last_match(1).to_i(16)].pack('C') }
    decoded.force_encoding(Encoding::UTF_8)
    decoded = decoded.encode(Encoding::UTF_8, invalid: :replace, undef: :replace) unless decoded.valid_encoding?
    decoded
  end

  def self.parse_role_list(raw, default: nil)
    list = raw.to_s.split(/[,\n]/).map { |part| decode_role_value(part.strip) }.compact_blank
    list.presence || Array(default)
  end

  # Same comparison Redmine uses for Group.named and lastname uniqueness: strip, then case-insensitive.
  def self.group_name_key(value)
    value.to_s.strip.downcase
  end

  def login_role_values
    raw = has_attribute?(:login_role_name) ? login_role_name : nil
    self.class.parse_role_list(raw, default: DEFAULT_LOGIN_ROLE)
  end

  def admin_role_values
    raw = has_attribute?(:admin_role_name) ? admin_role_name : nil
    self.class.parse_role_list(raw, default: DEFAULT_ADMIN_ROLE)
  end

  def reserved_role_values
    login_role_values | admin_role_values
  end

  def extract_roles(user_info)
    key = validate_user_roles.to_s.strip
    return [] if key.blank?

    pattern = /\A#{Regexp.escape(key)}(\.\d+)?\z/
    Array(user_info).each_with_object([]) do |(k, v), acc|
      acc << self.class.decode_role_value(v) if k.to_s.match?(pattern)
    end
  end

  def matching_groups(role_names)
    wanted = Array(role_names).filter_map { |name| name.to_s.strip.presence }.uniq
    return [] if wanted.blank?

    # Values are decoded once by extract_roles / parse_role_list. LOWER() matches
    # Redmine's Group.named and lastname uniqueness.
    Group.givable.where("LOWER(lastname) IN (#{wanted.map { 'LOWER(?)' }.join(', ')})", *wanted).to_a
  end

  # Claim values that should become groups: reserved login/admin values are dropped with the same
  # strip + case-insensitive key Redmine uses, so "Viewer" does not also create a group named viewer.
  def group_role_names(roles)
    reserved = reserved_role_values.map { |name| self.class.group_name_key(name) }
    Array(roles).reject { |name| reserved.include?(self.class.group_name_key(name)) }
  end

  # Existing groups always, missing ones only when create_missing_groups is on.
  # group_exclude_list blocks creation only; an already existing excluded group is still assigned.
  def sync_groups(role_names)
    wanted = Array(role_names).filter_map { |name| name.to_s.strip.presence }.uniq
    groups = matching_groups(wanted)
    return groups unless create_missing_groups_enabled?

    found = groups.map { |group| self.class.group_name_key(group.lastname) }
    excluded = excluded_group_values.map { |name| self.class.group_name_key(name) }
    wanted.each do |name|
      key = self.class.group_name_key(name)
      next if found.include?(key) || excluded.include?(key)

      created = create_group_for_role(name)
      next unless created

      groups << created
      found << key
    end
    groups
  end

  def excluded_group_values
    return [] unless has_attribute?(:group_exclude_list)

    self.class.parse_role_list(group_exclude_list)
  end

  def create_missing_groups_enabled?
    has_attribute?(:create_missing_groups) && create_missing_groups?
  end

  def role_grants_login?(roles)
    keys = role_keys(roles)
    keys.intersect?(role_keys(login_role_values)) || keys.intersect?(role_keys(admin_role_values))
  end

  def role_grants_admin?(roles)
    role_keys(roles).intersect?(role_keys(admin_role_values))
  end

  def update_from_parameters(params)
    self.oauth_name = params['oauth_name']
    self.site = params['site']
    self.client_id = params['client_id']
    # The secret is not sent back to the edit form, a blank value keeps the current one
    if new_record? || params['client_secret'].present?
      self.client_secret = Redmine::Ciphering.encrypt_text(params['client_secret'])
    end
    self.tenant_id = params['tenant_id']
    self.custom_name = params['custom_name']
    self.custom_auth_endpoint = params['custom_auth_endpoint']
    self.custom_token_endpoint = params['custom_token_endpoint']
    self.custom_profile_endpoint = params['custom_profile_endpoint']
    self.custom_scope = params['custom_scope']
    self.custom_uid_field = params['custom_uid_field']
    self.custom_email_field = params['custom_email_field']
    self.button_color_enabled = params['button_color_enabled'] || true
    self.button_color = params['button_color']
    self.button_icon = params['button_icon']
    self.custom_firstname_field = params['custom_firstname_field']
    self.custom_lastname_field = params['custom_lastname_field']
    self.custom_logout_endpoint = params['custom_logout_endpoint']
    self.validate_user_roles = params['validate_user_roles']
    self.enable_group_roles = params['enable_group_roles']
    self.login_role_name = params['login_role_name'] if has_attribute?(:login_role_name)
    self.admin_role_name = params['admin_role_name'] if has_attribute?(:admin_role_name)
    if has_attribute?(:create_missing_groups)
      self.create_missing_groups = ActiveModel::Type::Boolean.new.cast(params['create_missing_groups']) || false
    end
    self.group_exclude_list = params['group_exclude_list'] if has_attribute?(:group_exclude_list)
    self.oauth_version = params['oauth_version']
    self.identify_user_by = params['identify_user_by']
    self.auto_link_user = params['auto_link_user'] if params.key?('auto_link_user')
    self.email_verification_policy = params['email_verification_policy'] if params.key?('email_verification_policy')
    self.imap = params['imap']
    self.url_parameters = params['url_parameters']
    self.button_text = params['button_text']
  end

  def uid_namespace
    UID_NAMESPACE_ATTRIBUTES.map { |attribute| self[attribute].presence }
  end

  private

  def email_verification_policy_column?
    has_attribute?(:email_verification_policy)
  end

  def validate_restricted_email_policy
    case email_verification_policy
    when 'allow_linked_uid'
      return if identify_user_by == 'uid' && EMAIL_VERIFIED_CLAIM_PROVIDERS.include?(oauth_name)

      errors.add(:email_verification_policy, :oauth_linked_uid_policy_requires_uid)
    when 'allow_managed_login'
      return if identify_user_by == 'login' && MANAGED_LOGIN_PROVIDERS.include?(oauth_name)

      errors.add(:email_verification_policy, :oauth_managed_login_policy_requires_login)
    end
  end

  def validate_uid_namespace
    changed = UID_NAMESPACE_ATTRIBUTES.any? do |attribute|
      before, after = attribute_change_to_be_saved(attribute)
      before.presence != after.presence
    end
    return unless changed

    if oauth_identities.exists?
      errors.add(:base, :oauth_uid_namespace_changed)
    elsif [email_verification_policy, attribute_in_database(:email_verification_policy)].include?('allow_managed_login')
      errors.add(:base, :oauth_managed_login_namespace_changed)
    end
  end

  def reset_other_imap_providers
    OauthProvider.where.not(id: id).where(imap: true).update(imap: false)
  end

  def validate_role_name_lists
    raws = [login_role_name, admin_role_name]
    raws << group_exclude_list if has_attribute?(:group_exclude_list)
    raws.each do |raw|
      self.class.parse_role_list(raw).each do |role|
        next unless role.bytesize > ROLE_VALUE_MAX_LENGTH

        errors.add(:base, l(:error_oauth_role_value_too_long, max: ROLE_VALUE_MAX_LENGTH))
      end
    end
  end

  def create_group_for_role(name)
    name = name.to_s.strip
    return if name.blank?

    if name.length > GROUP_NAME_MAX_LENGTH
      Rails.logger.info("OAuth skipped group longer than #{GROUP_NAME_MAX_LENGTH}: #{name}")
      return
    end

    existing = find_givable_group(name)
    return existing if existing

    Group.create!(lastname: name)
  rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique => e
    Rails.logger.error("OAuth group create failed for #{name}: #{e.message}")
    find_givable_group(name)
  end

  def find_givable_group(name)
    matching_groups([name]).first
  end

  def role_keys(values)
    Array(values).filter_map { |value| self.class.group_name_key(value).presence }
  end
end
