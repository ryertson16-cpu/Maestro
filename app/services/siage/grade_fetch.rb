module Siage
  class GradeFetch
    def self.open!(professor:, classroom:, bimester:)
      professor.grade_fetch_requests.abertos.update_all(
        status: "failed",
        message: "Cancelada por nova tentativa.",
        updated_at: Time.current
      )
      vinculo = classroom.siage_classroom_bindings.order(:id).first
      professor.grade_fetch_requests.create!(
        classroom: classroom,
        bimester: bimester,
        siage_turma_id: vinculo&.siage_turma_id,
        componente: vinculo&.componente.presence || classroom.nome_da_disciplina,
        turma_name: classroom.name,
        status: "pending",
        stage: "entering",
        message: "Entrando no SIAGE",
        stage_started_at: Time.current
      )
    end

    def self.handoff(pedido, origin)
      token = ExtensionToken.generate(pedido.professor)
      {
        "cpf" => pedido.professor.cpf.to_s,
        "senha" => pedido.professor.siage_password.to_s,
        "escola" => pedido.professor.school&.name.to_s,
        "origin" => origin,
        "token" => token,
        "mode" => "grade_fetch",
        "job" => {
          "kind" => "grade_fetch",
          "status" => "aguardando-login",
          "request_id" => pedido.id,
          "siage_turma_id" => pedido.siage_turma_id.to_s,
          "componente" => pedido.componente.to_s,
          "turma" => pedido.turma_name.to_s,
          "bimester" => pedido.bimester,
          "token" => token,
          "origin" => origin.to_s,
          "criado" => Time.current.to_i
        }
      }
    end

    def self.advance!(pedido, stage:, status:, message: nil, siage_turma_id: nil, matches: nil, page_url: nil, page_title: nil, detail: nil)
      etapa = stage.presence || pedido.stage
      estado = status.presence || pedido.status
      pagina = page_url.presence || pedido.page_url
      mesma_etapa = pedido.stage == etapa && pedido.stage_started_at.present? && caminho(pedido.page_url) == caminho(pagina)
      atributos = {
        stage: etapa,
        status: estado,
        message: message.presence || pedido.stage_label,
        stage_started_at: mesma_etapa ? pedido.stage_started_at : Time.current,
        responded_at: Time.current
      }
      atributos[:siage_turma_id] = siage_turma_id if siage_turma_id.present?
      atributos[:matches] = matches if matches
      atributos[:page_url] = page_url if page_url.present?
      atributos[:page_title] = page_title if page_title.present?
      atributos[:detail] = detail if detail.present?
      pedido.update!(atributos)
      anotar(pedido)
      pedido
    end

    def self.propor_vinculo!(pedido, rows)
      achados = casar(pedido, rows)
      if achados.empty?
        nome = [ pedido.turma_name, pedido.componente ].compact_blank.join(" – ")
        advance!(pedido, stage: pedido.stage, status: "failed", message: "Não achei a turma #{nome} na lista do SIAGE")
      else
        advance!(pedido, stage: "opening_classroom", status: "awaiting_link", message: "Confirme a turma do SIAGE.", matches: achados)
      end
      pedido
    end

    def self.confirmar_vinculo!(pedido, siage_turma_id)
      escolhido = Array(pedido.matches).find { |item| item["siage_turma_id"].to_s == siage_turma_id.to_s } || {}
      sala = pedido.classroom
      if siage_turma_id.present?
        vinculo = pedido.professor.siage_classroom_bindings.find_or_initialize_by(siage_turma_id: siage_turma_id)
        vinculo.update!(
          classroom: sala,
          course: sala.course,
          componente: escolhido["componente"].presence || pedido.componente,
          turma_name: escolhido["turma"].presence || sala.name
        )
      end
      pedido.update!(
        siage_turma_id: siage_turma_id.presence || pedido.siage_turma_id,
        componente: escolhido["componente"].presence || pedido.componente,
        turma_name: escolhido["turma"].presence || pedido.turma_name,
        status: "pending",
        stage: "entering",
        message: "Entrando no SIAGE",
        stage_started_at: Time.current
      )
      pedido
    end

    def self.casar(pedido, rows)
      turma = NameKey.for(pedido.turma_name)
      componente = NameKey.for(pedido.componente)
      Array(rows).filter_map do |row|
        item = row.respond_to?(:to_unsafe_h) ? row.to_unsafe_h : row.to_h
        nome = NameKey.for(item["turma"])
        materia = NameKey.for(item["componente"])
        next unless mesma_turma?(turma, nome)
        next if componente.present? && materia.present? && !mesma_materia?(componente, materia)

        {
          "turma" => item["turma"].to_s,
          "componente" => item["componente"].to_s,
          "siage_turma_id" => item["siage_turma_id"].to_s
        }
      end.uniq
    end

    def self.mesma_turma?(esperada, atual)
      par_a = serie_e_letra(esperada)
      par_b = serie_e_letra(atual)
      return par_a == par_b if par_a && par_b

      atual.include?(esperada) || esperada.include?(atual)
    end

    def self.mesma_materia?(esperada, atual)
      atual.include?(esperada) || esperada.include?(atual)
    end

    def self.caminho(url)
      URI.parse(url.to_s).path.to_s.chomp("/")
    rescue URI::InvalidURIError
      ""
    end

    def self.serie_e_letra(texto)
      chave = texto.to_s
      chave = NameKey.for(chave) if chave.match?(/[^a-z0-9 ]/)
      achado = chave.match(/(\d+)\s*(?:a|o)?\s*(?:serie)?\s*-?\s*([a-z])/)
      achado && [ achado[1], achado[2] ]
    end

    def self.anotar(pedido)
      return if pedido.classroom_id.blank?

      envio = SiageShipment.where(
        professor: pedido.professor,
        classroom_id: pedido.classroom_id,
        kind: "grade_fetch",
        bimester: pedido.bimester
      ).newest.first
      nota = pedido.texto_visivel
      estado = pedido.status == "failed" ? "failed" : "exported"
      if envio
        linhas = envio.notes.to_s.split("\n").reject(&:blank?)
        linhas << nota unless linhas.last == nota
        envio.update!(status: estado, notes: linhas.last(12).join("\n"), exported_at: Time.current)
      else
        criada = SiageShipment.record!(
          professor: pedido.professor,
          classroom: pedido.classroom,
          kind: "grade_fetch",
          bimester: pedido.bimester,
          status: estado,
          filename: "busca de notas"
        )
        criada.update!(notes: nota)
      end
    end
  end
end