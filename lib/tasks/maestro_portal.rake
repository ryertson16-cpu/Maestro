namespace :maestro do
  namespace :portal do
    desc "Vincula alunos existentes a contas do portal. Idempotente."
    task vincular_alunos: :environment do
      antes = PortalAccount.count
      conflitos = PortalAccounts::Vincular.todos!
      contas = PortalAccount.count

      puts "Contas: #{contas} (criadas nesta execução: #{contas - antes})"
      puts "Contas com mais de um aluno: #{PortalAccount.joins(:students).group('portal_accounts.id').having('count(students.id) > 1').count.size}"
      %w[siage_turma nome_turma nome_escola manual].each do |metodo|
        puts "Vínculos #{metodo}: #{Student.where(portal_link_method: metodo).count}"
      end
      puts "Conta própria, sem par ainda: #{Student.where.not(portal_account_id: nil).where(portal_link_method: [ nil, '' ]).count}"
      pendentes = Student.where(portal_account_id: nil).includes(:professor).order(:name)
      puts "Pendentes: #{pendentes.count}"
      pendentes.limit(20).each do |aluno|
        puts "  - #{aluno.name} (#{aluno.professor.name})"
      end
      puts "  ..." if pendentes.count > 20
      puts "Conflitos não movidos: #{conflitos.size}"
    end

    desc "Simula uma mensagem recebida no WhatsApp da Lira. Uso: rails portal:simular_whatsapp NUMERO=5583... TEXTO=\"MAESTRO 4831\""
    task simular_whatsapp: :environment do
      numero = ENV["NUMERO"].to_s
      texto = ENV["TEXTO"].to_s
      if numero.blank? || texto.blank?
        abort "Informe NUMERO e TEXTO. Ex.: rails portal:simular_whatsapp NUMERO=5583999990000 TEXTO=\"MAESTRO 4831\""
      end

      resposta = Responsaveis::WhatsappConfirmacao.tratar(wa_id: numero, texto: texto)
      puts resposta.presence || "A Lira tratou esta mensagem no fluxo normal. Não era um código do portal."
    end

    desc "Remove responsáveis de teste e devolve a senha inicial do Alerrandro. Pede confirmação."
    task limpar_testes: :environment do
      nomes = [
        "Responsavel Teste Ficticio",
        "Joana Teste Ficticia",
        "Maria Teste Ficticia",
        "Ana Teste Ficticia"
      ]
      cpfs_de_teste = [ "98765432100" ]
      chaves = nomes.map { |nome| PortalAccounts::Nome.school_key(nome) }
      responsaveis = Responsavel.order(:nome).to_a.select do |conta|
        chaves.include?(PortalAccounts::Nome.school_key(conta.nome)) || cpfs_de_teste.include?(conta.cpf)
      end
      sem_vinculo = responsaveis.count { |conta| conta.responsavel_alunos.none? }
      cpfs = (responsaveis.map(&:cpf) + cpfs_de_teste).uniq
      convites = GuardianInvitation.includes(portal_account: :students).order(:created_at).select do |convite|
        chaves.include?(PortalAccounts::Nome.school_key(convite.nome)) || cpfs.include?(convite.cpf)
      end
      acessos = PortalAcesso.where(acessavel_type: "Responsavel", acessavel_id: responsaveis.map(&:id))
      contas = PortalAccount.includes(:students).order(:full_name).select do |conta|
        PortalAccounts::Nome.login(conta.full_name).include?("alerrandro")
      end

      puts "Responsáveis de teste: #{responsaveis.size} (#{sem_vinculo} sem vínculo; a conta sai mesmo assim)"
      responsaveis.each do |conta|
        vinculos = conta.responsavel_alunos.includes(portal_account: :students)
        filhos = vinculos.flat_map { |vinculo| vinculo.portal_account.students.map(&:name) }
        destino = filhos.presence&.join(", ") || "sem vínculo — a conta será apagada"
        puts "  - #{conta.nome} (#{conta.cpf_mascarado}) → #{destino}"
      end

      puts "Convites: #{convites.size}"
      convites.each do |convite|
        aluno = convite.portal_account.students.map(&:name).join(", ").presence || "conta #{convite.portal_account_id}"
        estado = convite.used_at.present? ? "usado" : "em aberto"
        puts "  - #{convite.nome.presence || 'sem nome'} para #{aluno} (#{estado})"
      end

      puts "Acessos desses responsáveis: #{acessos.count}"
      puts "Conta do Alerrandro:"
      if contas.empty?
        puts "  - não encontrada. Nada será alterado na senha."
      else
        contas.each do |conta|
          puts "  - #{conta.full_name} volta para a senha inicial \"#{PortalAccounts::Nome.senha_inicial(conta.full_name)}\", com troca obrigatória."
        end
      end

      if responsaveis.empty? && convites.empty? && contas.empty?
        puts "Nada para limpar."
        next
      end

      puts "Digite sim para apagar e redefinir a senha. Qualquer outra resposta cancela."
      confirmacao = $stdin.gets.to_s.strip.downcase
      unless confirmacao == "sim"
        puts "Nada foi alterado."
        next
      end

      ActiveRecord::Base.transaction do
        convites.each(&:destroy!)
        responsaveis.each(&:destroy!)
        contas.each(&:resetar_senha_inicial!)
      end

      puts "Limpeza concluída."
    end
  end
end

namespace :portal do
  desc "Simula uma mensagem recebida no WhatsApp da Lira."
  task simular_whatsapp: :environment do
    Rake::Task["maestro:portal:simular_whatsapp"].invoke
  end
end
