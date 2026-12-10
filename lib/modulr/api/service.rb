# frozen_string_literal: true

module Modulr
  module API
    class Service
      attr_reader :client

      def initialize(client)
        @client = client
      end

      def format_datetime(datetime)
        datetime.strftime("%Y-%m-%dT%H:%M:%S%z")
      end

      private def escape_path_segment(value)
        URI.encode_uri_component(value.to_s)
      end
    end
  end
end
