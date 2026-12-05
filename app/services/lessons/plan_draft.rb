module Lessons
  class PlanDraft
    def self.fill!(template)
      code = template.skill_codes.to_s.strip
      skill = BnccSkill.find_by(code: code) if code.present?
      if skill.nil?
        template.errors.add(:skill_codes, "escolha uma habilidade da BNCC para gerar o rascunho")
        return template
      end

      template.skill_codes = skill.code
      template.skills = skill.code
      template.title = template.title.presence || "#{skill.code} — #{skill.description.truncate(70)}"
      template.theme = template.theme.presence || skill.description.truncate(80)
      return template if remote!(template, skill)

      local!(template, skill)
      template
    end

    def self.local!(template, skill)
      template.objective = "Compreender e aplicar: #{skill.description}"
      template.content = skill.description
      template.methodology = "Exposição dialogada, exemplos do cotidiano da turma e registro no caderno."
      template.evaluation = "Perguntas orais e uma situação-problema sobre #{skill.code}."
    end

    def self.remote!(template, skill)
      return false unless defined?(Lira) && Lira.openai_configured?

      brain = Lira::Brains::OpenAi.new
      brain.prepare(
        system: "Você escreve um plano de aula curto em português para o professor editar. Responda apenas JSON com as chaves objective, content, methodology e evaluation.",
        history: [],
        user: "Habilidade #{skill.code}: #{skill.description}. Disciplina: #{template.course&.name || "não informada"}.",
        tools: []
      )
      turn = brain.complete
      return false unless turn && turn[:kind].to_s == "text"

      raw = turn[:content].to_s.sub(/\A```json\s*/i, "").sub(/```\z/, "")
      data = JSON.parse(raw)
      template.objective = data["objective"].presence || template.objective
      template.content = data["content"].presence || template.content
      template.methodology = data["methodology"].presence || template.methodology
      template.evaluation = data["evaluation"].presence || template.evaluation
      template.objective.present?
    rescue StandardError => error
      Rails.logger.warn("[PlanDraft] rascunho local: #{error.class}")
      false
    end
  end
end
