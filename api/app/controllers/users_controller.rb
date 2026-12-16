class UsersController < ApplicationController
  before_action -> { authorize_access(:organization_write?) }

  def index
    render json: organization.memberships.includes(:user).order(:id).map { |membership| member_json(membership) }
  end

  def create
    fields = params.expect(user: %i[name email password role])
    email = fields[:email].to_s.strip.downcase
    membership = organization.with_lock do
      user = User.find_by(email: email)
      user ||= User.create!(name: fields[:name], email: email, password: fields[:password])
      organization.memberships.create!(user: user, role: fields[:role])
    end
    render json: member_json(membership), status: :created
  end

  def update
    role = params.expect(user: [:role]).expect(:role)
    membership = organization.with_lock do
      member = organization.memberships.find_by!(user_id: params[:id])
      ensure_administrator!(member) unless role == "administrator"
      member.update!(role: role)
      member
    end
    render json: member_json(membership)
  end

  def destroy
    organization.with_lock do
      member = organization.memberships.find_by!(user_id: params[:id])
      ensure_administrator!(member)
      member.destroy!
    end
    head :no_content
  end

  private

  def ensure_administrator!(membership)
    return unless membership.administrator? && organization.memberships.administrator.count <= 1

    membership.errors.add(:role, "não é possível remover o último administrador da empresa")
    raise ActiveRecord::RecordInvalid, membership
  end

  def member_json(membership)
    membership.user.slice(:id, :name, :email).merge(role: membership.role)
  end
end
