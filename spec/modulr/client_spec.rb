# frozen_string_literal: true

require "base64"
require "openssl"

RSpec.describe Modulr::Client, :unit do
  let(:client) { initialize_client }

  describe ".idempotency_nonce" do
    before { stub_modulr_apikey_env_for_idempotency("api_key") }

    it "returns url-safe Base64 HMAC-SHA256(idempotency_key) with secret MODULR_APIKEY" do
      idempotency_key = "client-spec-op-789"
      expected = Base64.urlsafe_encode64(
        OpenSSL::HMAC.digest(OpenSSL::Digest.new("SHA256"), "api_key", idempotency_key)
      )
      expect(described_class.idempotency_nonce(idempotency_key)).to eq(expected)
    end

    it "is deterministic for the same idempotency_key" do
      key = "same-key"
      first_nonce = described_class.idempotency_nonce(key)
      second_nonce = described_class.idempotency_nonce(key)
      expect(first_nonce).to eq(second_nonce)
    end

    it "uses the given apikey instead of MODULR_APIKEY when one is passed" do
      stub_modulr_apikey_env_for_idempotency("env-api-key")
      expected = Base64.urlsafe_encode64(
        OpenSSL::HMAC.digest(OpenSSL::Digest.new("SHA256"), "given-api-key", "given-key")
      )

      expect(described_class.idempotency_nonce("given-key", apikey: "given-api-key")).to eq(expected)
    end
  end

  describe "base_url" do
    it "is required" do
      expect { described_class.new(apikey: "api_key") }.to raise_error(ArgumentError, /base_url is required/)
    end

    it "is required when it is nil, such as an unset environment variable" do
      expect { described_class.new(apikey: "api_key", base_url: nil) }.to raise_error(ArgumentError, /base_url is required/)
    end

    it "is kept as given" do
      client = described_class.new(apikey: "api_key", base_url: "https://api.example.test")

      expect(client.base_url).to eq("https://api.example.test")
    end
  end

  describe "#get" do
    before do
      stub_request(:get, %r{/test})
        .to_return(status: 200, body: "{}", headers: { "Content-Type" => "application/json" })
    end

    it "requests the path with sandbox authorization and JSON content type" do
      client.get("/test")

      expect(WebMock).to have_requested(:get, %r{/test}).with(
        headers: {
          "Authorization" => "api_key",
          "Content-Type" => "application/json",
        }
      )
    end

    it "does not add a query string when no options are passed" do
      client.get("/test")

      expect(WebMock).to(
        have_requested(:get, %r{/test}).with do |req|
          req.uri.query.nil?
        end
      )
    end

    it "merges options into the query string" do
      client.get(
        "/test",
        {
          filter: "active",
          page: 0,
          limit: 20,
        }
      )

      expect(WebMock).to have_requested(:get, %r{/test}).with(
        query: hash_including(
          "filter" => "active",
          "page" => "0",
          "limit" => "20"
        )
      )
    end

    it "does not send a body" do
      client.get("/test", { q: "x" })

      expect(WebMock).to(
        have_requested(:get, %r{/test}).with do |req|
          req.body.nil? || req.body.to_s.empty?
        end
      )
    end

    context "when idempotency_key is provided in options" do
      before { stub_modulr_apikey_env_for_idempotency }

      let(:idempotency_key) { "get-ignores-idempotency-key" }

      it "does not send x-mod-nonce or x-mod-retry headers" do
        client.get("/test", { q: "a", idempotency_key: idempotency_key })

        idempotency_header_names = %w[x-mod-nonce x-mod-retry]
        expect(WebMock).to(
          have_requested(:get, %r{/test}).with do |req|
            keys = (req.headers || {}).keys.map { |k| k.to_s.downcase }
            keys.none? { |k| idempotency_header_names.include?(k) }
          end
        )
      end

      it "does not include idempotency_key in the query string" do
        client.get("/test", { filter: "x", idempotency_key: idempotency_key })

        expect(WebMock).to(
          have_requested(:get, %r{/test}).with do |req|
            q = req.uri.query.to_s
            !q.include?("idempotency") && q.include?("filter")
          end
        )
      end
    end
  end

  describe "#post" do
    context "when idempotency_key is provided in options" do
      before do
        stub_request(:post, %r{/test}).to_return(
          status: 200,
          body: "{}",
          headers: { "Content-Type" => "application/json" }
        )
        stub_modulr_apikey_env_for_idempotency
      end

      let(:idempotency_key) { "post-idempotency-client-spec" }

      let(:payload) do
        {
          resource: "example",
          amount: "1.0",
          nested: { type: "A", code: "x" },
        }
      end

      it "sends x-mod-nonce and x-mod-retry derived from idempotency_key" do
        client.post("/test", payload, idempotency_key: idempotency_key)

        expect(WebMock).to have_requested(:post, %r{/test}).with(
          headers: modulr_idempotency_request_headers(idempotency_key),
          body: {
            resource: "example",
            amount: "1.0",
            nested: { type: "A", code: "x" },
          }
        )
      end

      it "does not put idempotency_key on the query string" do
        client.post("/test", { foo: "bar" }, idempotency_key: idempotency_key)
        expect(WebMock).to(
          have_requested(:post, %r{/test}).with do |req|
            modulr_request_query_excludes_idempotency_key?(req)
          end
        )
      end

      it "derives the nonce from the client's API key, not MODULR_APIKEY" do
        stub_modulr_apikey_env_for_idempotency("env-api-key")
        client_with_key = described_class.new(
          apikey: "client-api-key", base_url: described_class::SANDBOX_URL, logger_enabled: false
        )

        client_with_key.post("/test", payload, idempotency_key: idempotency_key)

        expect(WebMock).to have_requested(:post, %r{/test}).with(
          headers: modulr_idempotency_request_headers(idempotency_key, api_key: "client-api-key")
        )
      end
    end
  end

  describe "#put" do
    context "when idempotency_key is provided in options" do
      before do
        stub_request(:put, %r{/test}).to_return(
          status: 200,
          body: "{}",
          headers: { "Content-Type" => "application/json" }
        )
        stub_modulr_apikey_env_for_idempotency
      end

      let(:idempotency_key) { "put-idempotency-client-spec" }

      it "sends the same idempotency headers as post" do
        client.put(
          "/test",
          { state: "paused", tags: [], meta: {} },
          idempotency_key: idempotency_key
        )

        expect(WebMock).to have_requested(:put, %r{/test}).with(
          headers: modulr_idempotency_request_headers(idempotency_key),
          body: {
            state: "paused",
            tags: [],
            meta: {},
          }
        )
      end
    end
  end

  describe "authentication outside the sandbox" do
    let(:client) do
      initialize_client(
        apikey: "api_key", apisecret: "api_secret", base_url: "https://api.example.test", logger_enabled: false
      )
    end
    let(:requests) { [] }
    let(:sent_headers) { requests.last.headers.transform_keys(&:downcase) }
    let(:expected_signature) do
      Modulr::Auth::Signature.calculate(
        apikey: "api_key", apisecret: "api_secret", nonce: sent_headers["x-mod-nonce"], timestamp: sent_headers["date"]
      )
    end

    before do
      stub_request(:any, %r{api.example.test/test}).to_return do |request|
        requests << request
        { status: 200, body: "{}", headers: { "Content-Type" => "application/json" } }
      end
    end

    it "signs the request with the API secret instead of sending the bare API key" do
      client.get("/test")

      expect(sent_headers["authorization"]).to eq(expected_signature.authorization)
      expect(sent_headers["authorization"]).to start_with('Signature keyId="api_key"')
    end

    it "sends the date and nonce it signed" do
      client.get("/test")

      expect(Time.httpdate(sent_headers["date"])).to be_within(5).of(Time.now)
      expect(sent_headers["x-mod-nonce"]).not_to be_empty
    end

    context "when idempotency_key is provided" do
      before { stub_modulr_apikey_env_for_idempotency }

      it "signs with the idempotency nonce" do
        client.post("/test", { amount: "1.0" }, idempotency_key: "signed-idempotency-key")

        expect(sent_headers["x-mod-nonce"]).to eq(described_class.idempotency_nonce("signed-idempotency-key"))
        expect(sent_headers["authorization"]).to eq(expected_signature.authorization)
      end
    end
  end

  describe "Faraday error mapping" do
    let(:client) { initialize_client }
    let(:faraday_connection) { instance_double(Faraday::Connection) }

    before do
      allow(client).to receive(:connection).and_return(faraday_connection)
    end

    context "when Faraday raises ClientError" do
      let(:faraday_error) { Faraday::ClientError.new("the server responded with status 404") }

      before do
        allow(faraday_connection).to receive(:run_request).and_raise(faraday_error)
      end

      it "raises Modulr::ClientError" do
        expect { client.get("/any-path") }.to raise_error(Modulr::ClientError)
      end

      it "wraps the original Faraday::ClientError" do
        expect { client.get("/any-path") }.to raise_error(Modulr::ClientError) do |error|
          expect(error.wrapped_error).to be(faraday_error)
        end
      end
    end

    context "when Faraday raises ServerError" do
      let(:faraday_error) { Faraday::ServerError.new("the server responded with status 503") }

      before do
        allow(faraday_connection).to receive(:run_request).and_raise(faraday_error)
      end

      it "raises Modulr::ServerError" do
        expect { client.get("/any-path") }.to raise_error(Modulr::ServerError)
      end

      it "wraps the original Faraday::ServerError" do
        expect { client.get("/any-path") }.to raise_error(Modulr::ServerError) do |error|
          expect(error.wrapped_error).to be(faraday_error)
        end
      end
    end

    context "when Faraday raises TimeoutError" do
      before do
        allow(faraday_connection).to receive(:run_request).and_raise(
          Faraday::TimeoutError.new("execution expired")
        )
      end

      it "raises Modulr::TimeoutError" do
        expect { client.get("/any-path") }.to raise_error(Modulr::TimeoutError)
      end

      it "wraps the original Faraday::TimeoutError" do
        expect { client.get("/any-path") }.to raise_error(Modulr::TimeoutError) do |error|
          expect(error.wrapped_error).to be_a(Faraday::TimeoutError)
          expect(error.wrapped_error.message).to eq("execution expired")
        end
      end
    end

    context "when Faraday raises another StandardError (e.g. connection failure)" do
      let(:faraday_error) { Faraday::ConnectionFailed.new("Connection refused") }

      before do
        allow(faraday_connection).to receive(:run_request).and_raise(faraday_error)
      end

      it "raises Modulr::Error" do
        expect { client.get("/any-path") }.to raise_error(Modulr::Error)
      end

      it "does not raise a specialized Modulr client subclass" do
        expect { client.get("/any-path") }.to raise_error(Modulr::Error) do |error|
          expect(error).not_to be_a(Modulr::ClientError)
          expect(error).not_to be_a(Modulr::ServerError)
          expect(error).not_to be_a(Modulr::TimeoutError)
        end
      end

      it "wraps the original exception" do
        expect { client.get("/any-path") }.to raise_error(Modulr::Error) do |error|
          expect(error.wrapped_error).to be(faraday_error)
        end
      end
    end
  end

  describe "logger middleware" do
    let(:client) { described_class.new({ apikey: "api_key", base_url: described_class::SANDBOX_URL }.merge(options)) }
    let(:options) { {} }
    let(:handlers) { client.connection.builder.handlers }
    let(:logger) { instance_double(Faraday::Logging::Formatter, filter: nil) }

    it "registers Faraday::Response::Logger with the original configuration" do
      handler = handlers.last

      expect(handlers.map(&:klass)).to eq([
        Faraday::Response::RaiseError,
        Faraday::Response::Json,
        Faraday::Response::Logger,
      ])
      expect(handler.instance_variable_get(:@args)).to eq([nil, { headers: false, bodies: false }])

      handler.instance_variable_get(:@block).call(logger)
      expect(logger).to have_received(:filter).with(/("password":)"(\w+)"/, '\1[FILTERED]')
      expect(logger).to have_received(:filter).with(/(Authorization: ).*$/, '\1[FILTERED]')
      expect(logger).to have_received(:filter).with(/("secret":\s*)"[^"]*"/, '\1"[FILTERED]"')
    end

    context "with the default logger" do
      it "logs neither headers nor bodies" do
        stub_request(:post, /test/).to_return(
          status: 201,
          body: '{"config":{"secret":"response-secret"}}',
          headers: { "Content-Type" => "application/json" }
        )
        sandbox = described_class.new(apikey: "sandbox-api-key", base_url: described_class::SANDBOX_URL)

        expect { sandbox.post("/test", { config: { secret: "request-secret" } }) }.not_to output(
          /sandbox-api-key|request-secret|response-secret|Authorization/
        ).to_stdout
      end
    end

    context "with headers and bodies logged" do
      before do
        stub_request(:get, /test/)
          .to_return(status: 200, body: "{}", headers: { "Content-Type" => "application/json" })
      end

      it "keeps the sandbox API key out of the log" do
        sandbox = described_class.new(
          apikey: "sandbox-api-key", base_url: described_class::SANDBOX_URL,
          logger_options: { headers: true, bodies: true }
        )

        expect { sandbox.get("/test") }.to output(a_string_including("Authorization: [FILTERED]")).to_stdout
        expect { sandbox.get("/test") }.not_to output(/sandbox-api-key/).to_stdout
      end

      it "keeps the signature out of the log" do
        signed = described_class.new(
          apikey: "key-id", apisecret: "secret", base_url: "https://api.example.test",
          logger_options: { headers: true, bodies: true }
        )

        expect { signed.get("/test") }.not_to output(/key-id|signature=/).to_stdout
      end

      it "keeps the webhook secret out of the log, in requests and responses" do
        stub_request(:post, /test/).to_return(
          status: 201,
          body: '{"config":{"secret":"response-secret"}}',
          headers: { "Content-Type" => "application/json" }
        )
        sandbox = described_class.new(
          apikey: "sandbox-api-key", base_url: described_class::SANDBOX_URL,
          logger_options: { headers: true, bodies: true }
        )
        payload = { config: { secret: "request-secret" } }

        expect { sandbox.post("/test", payload) }.to output(a_string_including('"secret":"[FILTERED]"')).to_stdout
        expect { sandbox.post("/test", payload) }.not_to output(/request-secret|response-secret/).to_stdout
      end
    end

    context "when a custom middleware is provided" do
      let(:logger_middleware) { Class.new(Faraday::Middleware) }
      let(:options) { { logger_middleware: logger_middleware, logger_options: { log_level: :debug } } }

      it "registers that middleware with the extra options and the log filters" do
        handler = handlers.last

        expect(handlers.map(&:klass)).to eq([
          Faraday::Response::RaiseError,
          Faraday::Response::Json,
          logger_middleware,
        ])
        expect(handler.instance_variable_get(:@args)).to eq([nil, { headers: false, bodies: false, log_level: :debug }])

        handler.instance_variable_get(:@block).call(logger)
        expect(logger).to have_received(:filter).with(/("password":)"(\w+)"/, '\1[FILTERED]')
        expect(logger).to have_received(:filter).with(/(Authorization: ).*$/, '\1[FILTERED]')
      end
    end

    context "when logging is disabled" do
      let(:logger_middleware) { Class.new(Faraday::Middleware) }
      let(:options) { { logger_enabled: false, logger_middleware: logger_middleware } }

      it "does not register the middleware" do
        expect(handlers.map(&:klass)).to eq([
          Faraday::Response::RaiseError,
          Faraday::Response::Json,
        ])
      end
    end
  end

  describe "#inspect" do
    let(:client) do
      described_class.new(
        apikey: "the-key", apisecret: "the-secret", base_url: described_class::SANDBOX_URL,
        proxy: "http://user:proxy-pass@proxy.example", logger_enabled: false
      )
    end

    it "leaves the credentials out, pp included" do
      client.connection

      expect([client.inspect, client.pretty_inspect]).to eq(["#<Modulr::Client>", "#<Modulr::Client>\n"])
    end
  end
end
