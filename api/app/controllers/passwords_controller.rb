class PasswordsController < ApplicationController
  skip_before_action :require_membership
  rate_limit to: 5, within: 1.minute, with: -> {
    render_error("Muitas tentativas. Tente novamente mais tarde.", :too_many_requests)
  }

  def create
    email = params.expect(:email).to_s.strip.downcase
    unless ENV.values_at("ROUTEPACK_PUBLIC_URL", "ROUTEPACK_MAIL_FROM", "SMTP_ADDRESS").all?(&:present?)
      return render_error("A recuperação de senha por e-mail não foi configurada.", :service_unavailable)
    end

    User.find_by(email: email)&.send_reset_password_instructions
    head :no_content
  rescue Net::SMTPError, IOError, SocketError, SystemCallError, Timeout::Error => error
    Rails.logger.error("Falha ao enviar e-mail de redefinição (#{error.class}).")
    render_error("Não foi possível solicitar a redefinição agora.", :service_unavailable)
  end

  def update
    fields = params.expect(password_reset: %i[reset_password_token password password_confirmation])
    user = User.reset_password_by_token(fields)
    return render_error("Token inválido, expirado ou senha incompatível.", :unprocessable_content) unless user.errors.empty?

    reset_session
    head :no_content
  end
end
