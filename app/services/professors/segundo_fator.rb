module Professors
  class SegundoFator
    VALIDO_POR = 10.minutes

    def self.enviar!(professor)
      codigo = format("%06d", SecureRandom.random_number(1_000_000))
      professor.update_columns(
        two_factor_digest: Digest::SHA256.hexdigest(codigo),
        two_factor_sent_at: nil
      )
      ProfessorMailer.codigo(professor, codigo).deliver_now
      professor.update_columns(two_factor_sent_at: Time.current)
      true
    rescue StandardError => error
      Rails.logger.error("Segundo fator não enviado: #{error.class}: #{error.message}")
      false
    end

    def self.enviar_se_preciso!(professor)
      return true if professor.two_factor_sent_at.present? && professor.two_factor_sent_at > 9.minutes.ago

      enviar!(professor)
    end

    def self.valido?(professor, codigo)
      return false if professor.two_factor_digest.blank? || professor.two_factor_sent_at.blank?
      return false if professor.two_factor_sent_at < VALIDO_POR.ago

      informado = Digest::SHA256.hexdigest(codigo.to_s.gsub(/\D/, ""))
      ActiveSupport::SecurityUtils.secure_compare(professor.two_factor_digest, informado)
    end
  end
end
