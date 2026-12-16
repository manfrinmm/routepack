class SessionsController < ApplicationController
  skip_before_action :require_membership, only: %i[csrf login]
  rate_limit to: 10, within: 1.minute, only: :login, with: -> {
    render_error("Muitas tentativas de login. Tente novamente mais tarde.", :too_many_requests)
  }

  def csrf
    response.headers["Cache-Control"] = "no-store"
    render json: { csrf_token: form_authenticity_token }
  end

  def login
    credentials = params.expect(auth: %i[email password organization_id])
    email = credentials[:email].to_s.strip.downcase
    password = credentials[:password].to_s
    return render_error("Credenciais inválidas.", :unauthorized) if password.bytesize > 72

    user = User.find_for_database_authentication(email: email)
    unless user
      Devise::Encryptor.digest(User, password)
      return render_error("Credenciais inválidas.", :unauthorized)
    end
    return render_error("Credenciais inválidas.", :unauthorized) unless user.valid_password?(password)

    memberships = user.memberships
    membership = if credentials[:organization_id].present?
      memberships.find_by(organization_id: credentials[:organization_id])
    elsif memberships.one?
      memberships.first
    end
    return render_error("Informe uma empresa vinculada à sua conta.", :unprocessable_entity) unless membership

    reset_session
    session[:membership_id] = membership.id
    session[:auth_salt] = user.authenticatable_salt
    @membership = membership
    me
  end

  def me
    response.headers["Cache-Control"] = "no-store"
    render json: { user: pundit_user.user.slice(:id, :name, :email),
      organization: organization.slice(:id, :name), role: pundit_user.role,
      csrf_token: form_authenticity_token }
  end

  def logout
    reset_session
    head :no_content
  end
end
