class Professor < ApplicationRecord
  devise :database_authenticatable,
         :registerable,
         :recoverable,
         :rememberable,
         :validatable,
         :omniauthable,
         omniauth_providers: %i[google_oauth2 facebook instagram]

  has_many :identities,
           class_name: "ProfessorIdentity",
           dependent: :destroy

  has_one_attached :profile_photo
  has_one :school, dependent: :destroy

  has_many :courses, dependent: :destroy
  has_many :grade_levels, dependent: :destroy
  has_many :classrooms, dependent: :destroy
  has_many :students, dependent: :destroy
  has_many :student_occurrences, dependent: :destroy
  has_many :enrollments, dependent: :destroy
  has_many :attendance_records, dependent: :destroy
  has_many :school_courses, dependent: :destroy
  has_many :school_courses,
           dependent: :destroy
  has_many :lessons,
           dependent: :restrict_with_error

  has_many :activities,
           through: :lessons,
           source: :activities
  has_many :questions, dependent: :destroy
  has_many :enem_simulados, dependent: :destroy

  has_many :agent_conversations, dependent: :destroy
  has_many :pending_actions, dependent: :destroy
  has_many :siage_shipments, dependent: :destroy
  has_many :siage_classroom_bindings, dependent: :destroy
  has_many :siage_roster_imports, dependent: :destroy
  has_many :official_grade_imports, dependent: :destroy
  has_many :grade_fetch_requests, dependent: :destroy
  has_many :audit_events, dependent: :destroy
  has_many :school_calendar_days, dependent: :destroy
  has_many :outreach_contacts, dependent: :destroy
  has_many :timetable_entries, dependent: :destroy
  has_many :council_notes, dependent: :destroy
  has_many :bimester_actions, dependent: :destroy
  has_many :series_bimester_settings, dependent: :destroy
  has_many :lesson_plan_templates, dependent: :destroy
  has_many :projects, dependent: :destroy
  has_many :automation_rules, dependent: :destroy
  has_many :automation_notices, dependent: :destroy
  has_many :reminders, dependent: :destroy
  has_one :subscription, dependent: :destroy
  belongs_to :referred_by, class_name: "Professor", optional: true
  has_many :billing_events, dependent: :nullify
  has_many :desk_messages, dependent: :nullify

  after_create :start_maestro_subscription!
  after_create :marcar_segundo_fator_obrigatorio
  after_create :gerar_codigo_de_indicacao

  SEXES = %w[male female].freeze

  validates :name, presence: true
  validates :preferred_name, length: { maximum: 80 }
  validates :sex, inclusion: { in: SEXES }, allow_blank: true
  validates :whatsapp_number,
            uniqueness: { allow_blank: true }

  validates :cpf,
            uniqueness: { allow_blank: true },
            format: { with: /\A\d{11}\z/, message: "informe 11 dígitos" },
            allow_blank: true

  encrypts :siage_password

  before_validation :normalize_whatsapp_number
  before_validation :normalize_cpf
  before_validation :normalize_preferred_name
  before_validation :normalize_siage_password
  before_save :reset_whatsapp_welcome, if: :will_save_change_to_whatsapp_number?

  def greeting_name
    preferred_name.presence || name.to_s.split.first.presence
  end

  def timetable_search_names
    [greeting_name, name.to_s.split.first].compact.map(&:strip).uniq.select { |token| token.length >= 4 }
  end

  def timetable_discipline_names
    courses.active.order(:name).pluck(:name)
  end

  def feminine?
    sex == "female"
  end

  def courtesy_role
    feminine? ? "professora" : "professor"
  end

  def self.find_by_whatsapp(incoming)
    where.not(whatsapp_number: [nil, ""]).find do |professor|
      Lira::Phone.match?(professor.whatsapp_number, incoming)
    end
  end

  def lira_conversation_for(channel:, external_id:)
    agent_conversations.find_or_create_by!(
      channel: channel,
      external_id: external_id
    )
  end

  def needs_whatsapp_welcome?
    whatsapp_number.present? && whatsapp_welcome_sent_at.blank?
  end

  def maestro_full_access?
    platform_operator? || Billing::Access.allowed?(self)
  end

  def platform_operator?
    platform_admin? || Billing::Operator.owns?(email)
  end

  def grant_operator_subscription!
    return unless platform_operator?

    record = subscription || build_subscription
    already_open = record.persisted? &&
                   record.complimentary? &&
                   record.current_period_end.blank? &&
                   record.trial_ends_at.blank?
    return record if already_open

    record.assign_attributes(
      status: "complimentary",
      plan: "complimentary",
      trial_ends_at: nil,
      current_period_end: nil,
      asaas_checkout_url: nil
    )
    record.save!
    record
  end

  def initials
    parts = name.to_s.split
    letters = parts.first(2).map { |part| part[0] }.join
    letters.presence&.upcase || email.to_s.first&.upcase || "P"
  end

  def ensure_referral_code!
    gerar_codigo_de_indicacao
    referral_code
  end

  private

  def marcar_segundo_fator_obrigatorio
    update_column(:two_factor_required, true)
  end

  def gerar_codigo_de_indicacao
    return if referral_code.present?

    loop do
      code = SecureRandom.alphanumeric(8).downcase
      next if Professor.exists?(referral_code: code)

      update_column(:referral_code, code)
      break
    end
  end

  def start_maestro_subscription!
    return if subscription.present?

    if platform_operator?
      grant_operator_subscription!
      return
    end

    ends = Billing::Config::TRIAL_DAYS.days.from_now
    create_subscription!(
      status: "trialing",
      plan: "monthly",
      trial_ends_at: ends,
      current_period_end: ends
    )
  end

  def normalize_whatsapp_number
    self.whatsapp_number = Lira::Phone.digits(whatsapp_number).presence
  end

  def normalize_cpf
    self.cpf = cpf.to_s.gsub(/\D/, "").presence
  end

  def normalize_preferred_name
    self.preferred_name = preferred_name.to_s.strip.presence
  end

  def normalize_siage_password
    return unless will_save_change_to_siage_password?

    self.siage_password = siage_password.to_s.strip.presence
  end

  def reset_whatsapp_welcome
    self.whatsapp_welcome_sent_at = nil
  end
end
