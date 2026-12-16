class PasswordMailer < Devise::Mailer
  def reset_password_instructions(record, token, _options = {})
    url = URI.join(ENV.fetch("ROUTEPACK_PUBLIC_URL"), "/")
    url.query = URI.encode_www_form(reset_password_token: token)
    mail(to: record.email, from: ENV.fetch("ROUTEPACK_MAIL_FROM"), subject: "Redefinição de senha do RoutePack",
      body: "Abra este link para redefinir sua senha: #{url}\n\nIgnore esta mensagem se não solicitou a alteração.",
      content_type: "text/plain; charset=UTF-8")
  end
end
