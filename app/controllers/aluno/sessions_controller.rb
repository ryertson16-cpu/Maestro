class Aluno::SessionsController < Aluno::BaseController
  LIMITE_DE_LOGIN = ActiveSupport::Cache::MemoryStore.new

  skip_before_action :autenticar_aluno!
  skip_before_action :exigir_troca_de_senha

  rate_limit to: 10,
             within: 3.minutes,
             only: :create,
             name: "aluno-login",
             store: LIMITE_DE_LOGIN,
             by: -> { "#{request.remote_ip}:#{PortalAccounts::Nome.login(params[:nome])}" },
             with: -> {
               Rails.logger.info("[portal] login bloqueado por excesso de tentativas ip=#{request.remote_ip}")
               redirect_to aluno_entrar_path, alert: "Muitas tentativas. Espere alguns minutos e tente de novo."
             }

  def new
    @contas = []
  end

  def create
    contas = contas_autenticadas
    if contas.empty?
      flash.now[:alert] = "Nome ou senha incorretos."
      @contas = []
      render :new, status: :unprocessable_entity
      return
    end

    contas = filtrar_escola(contas)
    return if performed?
    contas = filtrar_turma(contas)
    return if performed?
    contas = filtrar_siage(contas)
    return if performed?

    if contas.size == 1
      entrar_no_portal(contas.first)
      if Maestro::PortalConfig.forcar_troca_senha && contas.first.must_change_password?
        redirect_to aluno_trocar_senha_path
      else
        redirect_to aluno_root_path
      end
    else
      @contas = contas
      render :new, status: :unprocessable_entity
    end
  end

  def destroy
    PortalAccounts::Sessao.limpar!(session, id_key: :portal_account_id)
    redirect_to aluno_entrar_path, notice: "Você saiu do portal."
  end

  private

  def contas_autenticadas
    login = PortalAccounts::Nome.login(params[:nome])
    return [] if login.blank?

    PortalAccount.ativas.where(login_normalizado: login).select do |conta|
      conta.authenticate(params[:senha]) && PortalAccounts::Acesso.pode_entrar?(conta)
    end
  end

  def filtrar_escola(contas)
    return contas if contas.size <= 1
    return pedir(contas) if params[:escola].blank?

    escolhidas = contas.select { |conta| chaves_escola(conta).include?(params[:escola]) }
    if escolhidas.empty?
      falha
      return []
    end
    escolhidas
  end

  def filtrar_turma(contas)
    return contas if contas.size <= 1
    return pedir(contas) if params[:turma].blank?

    escolhidas = contas.select { |conta| chaves_turma(conta).include?(params[:turma]) }
    if escolhidas.empty?
      falha
      return []
    end
    escolhidas
  end

  def filtrar_siage(contas)
    return contas if contas.size <= 1
    return pedir(contas) if params[:siage_registration].blank?

    digitos = params[:siage_registration].to_s.gsub(/\D/, "")
    escolhidas = contas.select { |conta| matriculas(conta).include?(digitos) }
    if escolhidas.size != 1
      falha
      return []
    end
    escolhidas
  end

  def pedir(contas)
    @contas = contas
    render :new, status: :unprocessable_entity
    []
  end

  def falha
    flash.now[:alert] = "Nome ou senha incorretos."
    @contas = []
    render :new, status: :unprocessable_entity
  end

  def chaves_escola(conta)
    conta.escolas.map { |nome| PortalAccounts::Nome.school_key(nome) }.uniq
  end

  def chaves_turma(conta)
    conta.turmas_ativas.map { |turma| PortalAccounts::Nome.chave_turma(turma) }
  end

  def matriculas(conta)
    valores = [ conta.siage_registration ]
    valores.concat(conta.students.pluck(:siage_registration))
    valores.filter_map { |valor| valor.to_s.gsub(/\D/, "").presence }
  end
end
