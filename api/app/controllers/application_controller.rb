class ApplicationController < ActionController::API
  include ActionController::RequestForgeryProtection
  include Pundit::Authorization

  protect_from_forgery with: :exception
  before_action :require_membership

  rescue_from ActionController::InvalidAuthenticityToken do
    render_error("Token de segurança inválido.", :unprocessable_entity)
  end
  rescue_from ActionController::ParameterMissing do
    render_error("Parâmetros obrigatórios ausentes ou inválidos.", :bad_request)
  end
  rescue_from Pundit::NotAuthorizedError do
    render_error("Você não tem permissão para esta operação.", :forbidden)
  end
  rescue_from ActiveRecord::RecordNotFound do
    render_error("Registro não encontrado.", :not_found)
  end
  rescue_from ActiveRecord::RecordInvalid do |error|
    render_error("Dados inválidos.", :unprocessable_entity, details: error.record.errors.to_hash)
  end
  rescue_from ActiveRecord::RecordNotUnique do
    render_error("Já existe um registro com esses dados.", :conflict)
  end

  private

  def pundit_user
    return @membership if defined?(@membership)

    member = Membership.includes(:organization, :user).find_by(id: session[:membership_id])
    @membership = member if member && ActiveSupport::SecurityUtils.secure_compare(
      member.user.authenticatable_salt.to_s, session[:auth_salt].to_s
    )
  end

  def organization = pundit_user.organization

  def require_membership
    render_error("Entre para continuar.", :unauthorized) unless pundit_user
  end

  def authorize_access(action)
    authorize :access, action
  end

  def render_error(message, status, **fields)
    render json: { error: message, **fields }, status: status
  end
end
