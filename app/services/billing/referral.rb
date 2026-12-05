module Billing
  class Referral
    def self.grant!(professor)
      return if professor.referred_by_id.blank? || professor.referral_rewarded_at.present?

      referrer = Professor.find_by(id: professor.referred_by_id)
      return if referrer.blank?

      subscription = referrer.subscription || referrer.build_subscription(plan: "monthly", status: "active")
      base = [ subscription.current_period_end, Time.current ].compact.max
      subscription.assign_attributes(
        status: "active",
        current_period_end: base + 1.month,
        plan: subscription.plan.presence || "monthly"
      )
      subscription.save!
      professor.update_column(:referral_rewarded_at, Time.current)
    end
  end
end
