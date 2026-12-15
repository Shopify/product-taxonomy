# frozen_string_literal: true

require "logger"
require "benchmark"

module ProductTaxonomy
  class Command
    attr_reader :logger, :options

    def initialize(options)
      @options = options
      @logger = Logger.new($stdout, level: :info)
      @logger.formatter = proc { |_, _, _, msg| "#{msg}\n" }
      @logger.level = :debug if options[:verbose]
      @logger.level = :error if options[:quiet]
    end

    def run(...)
      elapsed = Benchmark.realtime do
        execute(...)
      end
      logger.info("Completed in #{elapsed.round(2)} seconds")
    end

    def execute(...)
      raise NotImplementedError, "#{self.class}#execute must be implemented"
    end

    def load_taxonomy
      ProductTaxonomy::Loader.load(data_path: ProductTaxonomy.data_path)
    end

    def validate_and_sanitize_version!(version)
      return version if version.nil?

      sanitized_version = version.to_s.strip
      unless sanitized_version.match?(/\A[a-zA-Z0-9.-]+\z/) && !sanitized_version.include?("..")
        raise ArgumentError,
          "Invalid version format. Version can only contain alphanumeric characters, dots, and dashes."
      end

      sanitized_version
    end

    def version_file_path
      File.expand_path("../VERSION", ProductTaxonomy.data_path)
    end

    # The ID ledger of a type, loaded once per command so that every ID the command assigns is recorded in it.
    #
    # @param type [String] One of {IdLedger::TYPES}.
    # @return [IdLedger]
    def id_ledger(type)
      (@id_ledgers ||= {})[type] ||= IdLedger.load(type)
    end

    # Record a newly assigned ID in its ledger, with the current VERSION. {#write_id_ledgers} saves it.
    def record_id(type, id, key)
      id_ledger(type).add(id, key, IdLedger.current_version)
    end

    def write_id_ledgers
      @id_ledgers&.each_value(&:write)
    end

    def locales_defined_in_data_path
      glob = Dir.glob(File.expand_path("localizations/categories/*.yml", ProductTaxonomy.data_path))
      glob.map { File.basename(_1, ".yml") }
    end
  end
end
