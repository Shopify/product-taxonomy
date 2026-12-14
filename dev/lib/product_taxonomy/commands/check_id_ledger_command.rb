# frozen_string_literal: true

module ProductTaxonomy
  # Checks the ID ledger and the data of the working tree against a base revision; see {IdLedgerCheck}.
  class CheckIdLedgerCommand < Command
    MAX_REPORTED_ERRORS = 50

    def initialize(options)
      super
      @base = options[:base] || "HEAD^1"
    end

    def execute
      base = IdLedgerCheck::Revision.new(@base, repo_root: File.expand_path("..", ProductTaxonomy.data_path))
      logger.info("Checking the ID ledger in data/ids/ against #{@base} (#{base.sha})")
      check = IdLedgerCheck.new(base:, head: IdLedgerCheck::WorkingTree.new(ProductTaxonomy.data_path))
      check.notes.each { logger.info(_1) }
      errors = check.errors
      return logger.info("Every ID keeps its meaning") if errors.empty?

      errors.first(MAX_REPORTED_ERRORS).each { logger.error("- #{_1}") }
      logger.error("- ...and #{errors.size - MAX_REPORTED_ERRORS} more") if errors.size > MAX_REPORTED_ERRORS
      raise "The ID ledger check found #{errors.size} problem(s), listed above."
    end
  end
end
