# frozen_string_literal: true

RSpec.describe Modulr::API::Service, :unit, type: :client do
  let(:client) { initialize_client }
  let(:id) { "C2188C26/../payments?x" }
  let(:escaped_id) { Regexp.escape("C2188C26%2F..%2Fpayments%3Fx") }

  it "escapes the customer id in customers find" do
    stub_request(:get, %r{/customers/}).to_return(read_http_response_fixture("customers/find", "success"))

    Modulr::API::CustomersService.new(client).find(id: id)

    expect(WebMock).to have_requested(:get, %r{/customers/#{escaped_id}})
  end

  it "escapes the account id in accounts find" do
    stub_request(:get, %r{/accounts/}).to_return(read_http_response_fixture("accounts/find", "success"))

    Modulr::API::AccountsService.new(client).find(id: id)

    expect(WebMock).to have_requested(:get, %r{/accounts/#{escaped_id}})
  end

  it "escapes the customer id in accounts create" do
    stub_request(:post, %r{/customers/}).to_return(read_http_response_fixture("accounts/create", "success"))

    Modulr::API::AccountsService.new(client).create(customer_id: id, currency: "GBP", product_code: "PRODUCT")

    expect(WebMock).to have_requested(:post, %r{/customers/#{escaped_id}/accounts})
  end

  it "escapes the account id in accounts close" do
    stub_request(:post, %r{/accounts/}).to_return(read_http_response_fixture("accounts/close", "success"))

    Modulr::API::AccountsService.new(client).close(account_id: id)

    expect(WebMock).to have_requested(:post, %r{/accounts/#{escaped_id}/close})
  end

  it "escapes the account id in transactions list" do
    stub_request(:get, %r{/accounts/}).to_return(read_http_response_fixture("transactions/list", "success"))

    Modulr::API::TransactionsService.new(client).list(account_id: id)

    expect(WebMock).to have_requested(:get, %r{/accounts/#{escaped_id}/transactions})
  end

  it "escapes the customer id and the notification id in notifications find" do
    stub_request(:get, %r{/customers/}).to_return(read_http_response_fixture("notifications/find", "success"))

    Modulr::API::NotificationsService.new(client).find(id: id, customer_id: id)

    expect(WebMock).to have_requested(:get, %r{/customers/#{escaped_id}/notifications/#{escaped_id}})
  end

  it "escapes the customer id and the notification id in notifications update" do
    stub_request(:put, %r{/customers/}).to_return(read_http_response_fixture("notifications/update", "success"))

    Modulr::API::NotificationsService.new(client).update(
      id: id, customer_id: id, status: "INACTIVE", destinations: ["https://foo.bar"], config: { retry: true }
    )

    expect(WebMock).to have_requested(:put, %r{/customers/#{escaped_id}/notifications/#{escaped_id}})
  end

  it "escapes the partner id in notifications list" do
    stub_request(:get, %r{/partners/}).to_return(read_http_response_fixture("notifications/list", "success"))

    Modulr::API::NotificationsService.new(client).list(partner_id: id)

    expect(WebMock).to have_requested(:get, %r{/partners/#{escaped_id}/notifications})
  end
end
