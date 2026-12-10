# frozen_string_literal: true

require "spec_helper"

RSpec.describe Modulr::Error, :unit do
  describe "#message" do
    context "when wrapped error has a Hash response" do
      subject(:error) { described_class.new(wrapped_error) }

      let(:response) { { status: 400, body: '{"iban":"ES9121000418450200051332","error":"invalid"}' } }
      let(:wrapped_error) { Faraday::ClientError.new("the server responded with status 400", response) }

      it "excludes the response body from the message while keeping accessors" do
        expect(error.message).to include("Status: 400")
        expect(error.message).to include("Faraday::ClientError: the server responded with status 400")
        expect(error.message).not_to include("ES9121000418450200051332")
        expect(error.message).not_to include("Response:")
        expect(error.status).to eq(400)
        expect(error.response).to eq(response)
        expect(error.wrapped_error).to be(wrapped_error)
      end
    end

    context "when wrapped error has a response object" do
      subject(:error) { described_class.new(wrapped_error) }

      let(:response) { instance_double(Faraday::Response, status: 502, body: '{"customerName":"Jane Doe"}') }
      let(:wrapped_error) { Faraday::ServerError.new("bad gateway", response) }

      it "excludes the response body from the message while keeping accessors" do
        expect(error.message).to include("Status: 502")
        expect(error.message).to include("Faraday::ServerError: bad gateway")
        expect(error.message).not_to include("Jane Doe")
        expect(error.message).not_to include("Response:")
        expect(error.status).to eq(502)
        expect(error.response).to be(response)
      end
    end

    context "when wrapped error has no response" do
      subject(:error) { described_class.new(wrapped_error) }

      let(:wrapped_error) { Faraday::ConnectionFailed.new("Connection refused") }

      it "falls back to the wrapped error message" do
        expect(error.message).to eq("Connection refused")
        expect(error.status).to be_nil
        expect(error.response).to be_nil
      end
    end
  end
end
