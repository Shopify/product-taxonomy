# frozen_string_literal: true

module ProductTaxonomy
  # Adds a line to the ID ledger for each record that has none, and updates the key of each renamed record. Use it
  # after adding or renaming records without the add commands.
  class SyncIdLedgerCommand < Command
    def execute
      version = IdLedger.current_version
      IdLedger::TYPES.each do |type|
        ledger = IdLedger.load(type)
        added, renamed = ledger.sync(IdLedger.records_in_data(type), version)
        if added.zero? && renamed.zero?
          logger.info("data/ids/#{type}.tsv is up to date")
        else
          ledger.write
          logger.info("data/ids/#{type}.tsv: added #{added} line(s) and updated #{renamed} key(s)")
        end
      end
    end
  end
end
