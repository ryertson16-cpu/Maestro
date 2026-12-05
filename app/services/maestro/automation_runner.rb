module Maestro
  class AutomationRunner
    def initialize(professor, now: Time.current)
      @professor = professor
      @now = now
    end

    def call
      AutomationRule.ensure_defaults_for!(@professor)

      @professor.automation_rules.enabled.find_each do |rule|
        next unless rule.due?(@now)
        next if rule.silenced?(@now)
        next unless send(:"run_#{rule.kind}", rule)

        rule.mark_ran!(@now)
      end
    end

    private

    def run_morning_call(rule)
      briefing = Maestro::TodayBriefing.new(professor: @professor, date: @now.to_date)
      if !briefing.school_day?
        return true
      end

      waiting = briefing.classrooms_waiting_call
      if waiting.empty?
        return @now.hour >= 18
      end

      names = waiting.map(&:name)
      classroom = waiting.first
      snapshot = {
        "ids" => waiting.map { |room| room.id.to_s },
        "names" => waiting.to_h { |room| [ room.id.to_s, room.name ] }
      }
      deliver_if_changed(
        rule: rule,
        snapshot: snapshot,
        title: "Chamada em aberto",
        url: attendance_url(classroom)
      ) { |delta, previous| call_change(names, delta, previous) }
      true
    end

    def run_siage_pending(rule)
      summary = Siage::Ledger.new(professor: @professor).summary
      pending = summary[:pending].to_i
      failed = summary[:failed].to_i
      return true if pending.zero? && failed.zero?

      snapshot = { "pending" => pending, "failed" => failed }
      deliver_if_changed(
        rule: rule,
        snapshot: snapshot,
        title: "SIAGE",
        url: helpers.siage_ledger_path
      ) { |_delta, previous| siage_change(snapshot, previous) }
      true
    end

    def run_monitoring(rule)
      report = Monitoring::AlertReport.new(professor: @professor)
      entries = report.alerted_entries
      return true if entries.empty?

      snapshot = {
        "ids" => entries.map { |entry| entry["id"] },
        "names" => entries.to_h { |entry| [ entry["id"], entry["name"] ] }
      }
      deliver_if_changed(
        rule: rule,
        snapshot: snapshot,
        title: "Monitoramento",
        url: helpers.monitoring_path
      ) { |delta, previous| monitoring_change(entries.size, delta, previous) }
      true
    end

    def run_busca_ativa(rule)
      entries = Monitoring::BuscaAtiva.call(@professor, on: @now.to_date)
      return true if entries.empty?

      snapshot = {
        "ids" => entries.map { |entry| "#{entry.student.id}:#{entry.classroom.id}" },
        "names" => entries.to_h { |entry| [ "#{entry.student.id}:#{entry.classroom.id}", "#{entry.student.name} (#{entry.classroom.name})" ] }
      }
      deliver_if_changed(
        rule: rule,
        snapshot: snapshot,
        title: "Busca ativa",
        url: helpers.monitoring_busca_ativa_path
      ) { |delta, previous| busca_change(entries, delta, previous) }
      true
    end

    def run_weekly_backup(rule)
      record_notice(
        rule: rule,
        fingerprint: "weekly_backup:#{@now.to_date.cwyear}-#{@now.to_date.cweek}",
        title: "Backup do caderno",
        body: "Os dados do caderno ficam no servidor do Maestro. Guarde uma cópia exportada se quiser um backup seu.",
        url: helpers.settings_path
      )
      true
    end

    def deliver_if_changed(rule:, snapshot:, title:, url:)
      previous = @professor.automation_notices.where(kind: rule.kind).newest.first
      delta = NoticeDelta.compare(previous&.payload, snapshot)
      return previous if delta.same?

      record_notice(
        rule: rule,
        fingerprint: "#{rule.kind}:#{@now.to_date}:#{delta.signature}",
        title: title,
        body: yield(delta, previous&.payload),
        url: url,
        payload: snapshot
      )
    end

    def record_notice(rule:, fingerprint:, title:, body:, url:, payload: {})
      notice = @professor.automation_notices.find_or_initialize_by(fingerprint: fingerprint)
      created = notice.new_record?
      notice.kind = rule.kind
      notice.title = title
      notice.body = body
      notice.url = url
      notice.payload = payload
      notice.save!

      if created && rule.whatsapp?
        Maestro::DeliverAutomationWhatsappJob.perform_later(notice.id)
      end

      notice
    end

    def call_change(names, delta, previous)
      return call_body(names) if previous.blank?

      novos = delta.entered.map { |entry| entry["name"] }.compact_blank
      return call_body(names) if novos.empty?

      "Também ficou sem chamada: #{novos.to_sentence}."
    end

    def monitoring_change(total, delta, previous)
      return monitoring_body(total) if previous.blank? || delta.entered.empty?

      names = delta.entered.filter_map { |entry| entry["name"].presence }.first(3)
      extra = delta.entered.size - names.size
      frase = "+#{delta.entered.size} #{delta.entered.size == 1 ? "aluno entrou" : "alunos entraram"} em alerta desde o último aviso"
      return "#{frase}." if names.empty?

      lista = names.to_sentence
      lista = "#{lista} e mais #{extra}" if extra.positive?
      "#{frase}: #{lista}."
    end

    def siage_change(snapshot, previous)
      return Siage::Ledger.aviso(@professor) if previous.blank?

      "O livro-razão mudou: eram #{previous["failed"].to_i} falhas e #{previous["pending"].to_i} pendências; agora são #{snapshot["failed"]} falhas e #{snapshot["pending"]} pendências."
    end

    def call_body(names)
      if names.one?
        "Ainda não houve chamada na turma #{names.first}."
      else
        "Ainda não houve chamada em #{names.to_sentence}."
      end
    end

    def busca_change(entries, delta, previous)
      return busca_body(entries) if previous.blank? || delta.entered.empty?

      names = delta.entered.filter_map { |entry| entry["name"].presence }.first(4)
      return busca_body(entries) if names.empty?

      "Entrou na busca ativa: #{names.to_sentence}."
    end

    def busca_body(entries)
      names = entries.first(4).map { |entry| entry.student.name }
      "#{entries.size} na busca ativa desta semana: #{names.to_sentence}."
    end

    def monitoring_body(total)
      if total == 1
        "1 aluno está em alerta de nota, atividade ou frequência."
      else
        "#{total} alunos estão em alerta de nota, atividade ou frequência."
      end
    end

    def attendance_url(classroom)
      helpers.attendance_records_path(
        classroom_id: classroom.id,
        attendance_date: @now.to_date
      )
    end

    def helpers
      Rails.application.routes.url_helpers
    end
  end
end
