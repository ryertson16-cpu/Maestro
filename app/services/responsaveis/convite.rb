module Responsaveis
  class Convite
    def self.receber_dados(convite, params)
      new(convite).receber_dados(params)
    end

    def self.confirmar_codigo(convite, codigo)
      new(convite).confirmar_codigo(codigo)
    end

    def self.confirmar_senha(convite, senha)
      new(convite).confirmar_senha(senha)
    end

    def self.confirmar_whatsapp(convite)
      new(convite).send(:criar_conta)
    end

    def initialize(convite)
      @convite = convite
    end

    def receber_dados(params)
      return { erro: "Este convite não está mais válido." } unless @convite.aberto?

      @convite.assign_attributes(
        nome: params[:nome].to_s.squish,
        cpf: params[:cpf].to_s,
        whatsapp: params[:whatsapp].to_s,
        parentesco: params[:parentesco].to_s
      )

      cpf = Responsavel.digitos(params[:cpf])
      return { erro: "Informe um CPF válido." } unless Responsavel.cpf_valido?(cpf)
      return { erro: "Escolha o parentesco." } unless ResponsavelAluno::PARENTESCOS.include?(params[:parentesco].to_s)
      return { erro: "Informe o nome." } if params[:nome].to_s.squish.blank?
      return { erro: "Informe o WhatsApp com DDD." } if Lira::Phone.digits(params[:whatsapp]).length < 10

      existente = Responsavel.find_by(cpf: cpf)
      if existente
        if ResponsavelAluno.exists?(responsavel: existente, portal_account_id: @convite.portal_account_id)
          return { erro: "Este responsável já está vinculado a este aluno." }
        end

        @convite.update!(cpf: cpf, nome: params[:nome].to_s.squish, whatsapp: Lira::Phone.digits(params[:whatsapp]), parentesco: params[:parentesco])
        return { pedir_senha: true }
      end

      senha = params[:senha].to_s
      if senha.length < 6
        return { erro: "Use uma senha com pelo menos 6 caracteres." }
      end
      if senha != params[:senha_confirmacao].to_s
        return { erro: "A confirmação não é igual à senha." }
      end

      @convite.update!(
        nome: params[:nome].to_s.squish,
        cpf: cpf,
        whatsapp: Lira::Phone.digits(params[:whatsapp]),
        parentesco: params[:parentesco],
        password: senha
      )
      @convite.gerar_codigo!
      { codigo: true }
    end

    def confirmar_senha(senha)
      return { erro: "Este convite não está mais válido." } unless @convite.aberto?

      conta = Responsavel.find_by(cpf: @convite.cpf)
      return { erro: "Informe o CPF de novo." } if conta.blank?
      return { erro: "Senha incorreta." } unless conta.authenticate(senha)
      return { erro: "Este responsável já está vinculado a este aluno." } if ResponsavelAluno.exists?(responsavel: conta, portal_account_id: @convite.portal_account_id)
      return { erro: "Este aluno já tem 4 responsáveis." } if @convite.portal_account.responsavel_alunos.count >= GuardianInvitation::LIMITE_RESPONSAVEIS

      ResponsavelAluno.create!(
        responsavel: conta,
        portal_account: @convite.portal_account,
        parentesco: @convite.parentesco
      )
      @convite.update!(used_at: Time.current)
      { ok: true }
    end

    private

    def criar_conta
      return { erro: "Este convite não está mais válido." } unless @convite.aberto?
      return { erro: "Este aluno já tem 4 responsáveis." } if @convite.portal_account.responsavel_alunos.count >= GuardianInvitation::LIMITE_RESPONSAVEIS

      Responsavel.transaction do
        conta = Responsavel.create!(
          nome: @convite.nome,
          cpf: @convite.cpf,
          whatsapp: @convite.whatsapp,
          password_digest: @convite.password_digest,
          must_change_password: false
        )
        ResponsavelAluno.create!(
          responsavel: conta,
          portal_account: @convite.portal_account,
          parentesco: @convite.parentesco
        )
        @convite.update!(used_at: Time.current)
      end
      { ok: true }
    rescue ActiveRecord::RecordInvalid
      { erro: "Não foi possível concluir o cadastro." }
    end
  end
end
