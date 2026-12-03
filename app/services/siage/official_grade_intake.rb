module Siage
  class OfficialGradeIntake
    def self.call(professor:, payload:, substituir: false)
      preview = OfficialGradePreview.new(professor: professor, payload: payload).as_json
      status = preview["ok"] == false || preview["empty"] ? "empty" : "pending_review"
      if substituir
        atual = leitura_igual(professor, payload)
        if atual
          atual.update!(
            status: status,
            payload: payload,
            preview: preview,
            error_message: preview["error"],
            created_at: Time.current
          )
          return atual
        end
      else
        professor.official_grade_imports.where(status: "pending_review").update_all(status: "cancelled", updated_at: Time.current)
      end
      professor.official_grade_imports.create!(
        status: status,
        payload: payload,
        preview: preview,
        error_message: preview["error"]
      )
    end

    def self.leitura_igual(professor, payload)
      dados = payload.is_a?(Hash) ? payload.deep_stringify_keys : {}
      turma = dados["siage_turma_id"].to_s
      bimestre = dados["bimester"].to_i
      componente = NameKey.for(dados["componente"])
      professor.official_grade_imports.where(status: "pending_review").order(created_at: :desc).find do |item|
        anterior = item.payload.is_a?(Hash) ? item.payload : {}
        anterior["siage_turma_id"].to_s == turma &&
          anterior["bimester"].to_i == bimestre &&
          NameKey.for(anterior["componente"]) == componente
      end
    end
  end
end