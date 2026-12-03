module PortalAccounts
  class Renomear
    def self.call(student, nome:)
      nome = nome.to_s.strip
      return { redefiniu: false } if nome.blank?

      conta = PortalAccount.find_by(id: student.portal_account_id)
      solo = conta.present? && Student.where(portal_account_id: conta.id).where.not(id: student.id).none?
      senha_inicial = solo && conta.must_change_password?
      student.update_columns(name: nome, updated_at: Time.current) if student.name != nome
      return { redefiniu: false } unless solo

      login = Nome.login(nome)
      mudou = conta.full_name != nome || conta.login_normalizado != login
      conta.update!(full_name: nome, login_normalizado: login) if mudou
      if senha_inicial && mudou
        conta.resetar_senha_inicial!
        { redefiniu: true }
      else
        { redefiniu: false }
      end
    end
  end
end
