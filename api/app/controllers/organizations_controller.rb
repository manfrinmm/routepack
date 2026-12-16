class OrganizationsController < ApplicationController
  def show
    authorize_access(:organization_read?)
    render json: company_details
  end

  def update
    authorize_access(:organization_write?)
    attributes = params.expect(organization: [:name, :document, { depot_address: AddressRegistration::PARAMS }])
    fields = attributes.delete(:depot_address)
    address = nil
    organization.with_lock do
      if fields
        current = organization.depot_address
        current = nil if current && organization.orders.exists?(address_id: current.id) && fields.key?(:coordinates)
        address = AddressRegistration.resolve(organization, fields, current: current, depot: true)
        address.save! if address.new_record? || address.has_changes_to_save?
        organization.depot_address = address
      end
      organization.update!(attributes)
    end
    error = AddressRegistration.enqueue(address)
    render json: company_details.merge(error ? { geocoding_error: error } : {})
  end

  def depot
    authorize_access(:organization_read?)
    render json: organization.depot_address&.details
  end

  def set_depot
    authorize_access(:organization_write?)
    address = organization.addresses.find(params.expect(:address_id))
    return render_error("O depósito precisa de coordenadas confirmadas.", :unprocessable_entity) unless address.ready?

    organization.update!(depot_address: address)
    render json: address.snapshot
  end

  private

  def company_details
    organization.slice(:id, :name, :document, :depot_address_id).merge(depot_address: organization.depot_address&.details)
  end
end
