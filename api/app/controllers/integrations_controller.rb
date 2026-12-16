class IntegrationsController < ApplicationController
  before_action -> { authorize_access(:organization_write?) }

  def index
    render json: Integration.where(organization: organization).order(:id).as_json(except: :token_digest)
  end

  def create
    integration = Integration.new(organization: organization, provider: params.expect(integration: [:provider]).expect(:provider))
    token = integration.issue_token
    integration.save!
    response.headers["Cache-Control"] = "no-store"
    render json: integration.as_json(except: :token_digest).merge(webhook_token: token), status: :created
  end

  def update
    integration = find_integration
    fields = params.expect(integration: %i[provider active rotate_token])
    integration.assign_attributes(fields.except(:rotate_token))
    token = integration.issue_token if fields[:rotate_token] == true
    integration.save!
    response.headers["Cache-Control"] = "no-store"
    render json: integration.as_json(except: :token_digest).merge(token ? { webhook_token: token } : {})
  end

  def test
    integration = find_integration
    render json: integration.slice(:active, :last_received_at).merge(direction: "inbound")
  end

  private

  def find_integration = Integration.where(organization: organization).find(params[:id])
end
