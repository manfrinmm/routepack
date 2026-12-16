class OrganizationsController < ApplicationController
  def show
    authorize_access(:organization_read?)
    render json: organization.slice(:id, :name, :document, :depot_address_id)
  end

  def update
    authorize_access(:organization_write?)
    organization.update!(params.expect(organization: %i[name document]))
    render json: organization.slice(:id, :name, :document, :depot_address_id)
  end

  def depot
    authorize_access(:organization_read?)
    render json: organization.depot_address&.snapshot
  end

  def set_depot
    authorize_access(:organization_write?)
    address = organization.addresses.find(params.expect(:address_id))
    organization.update!(depot_address: address)
    render json: address.snapshot
  end
end
