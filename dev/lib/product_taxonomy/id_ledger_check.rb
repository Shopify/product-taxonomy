# frozen_string_literal: true

require "open3"
require "set"

module ProductTaxonomy
  # Checks that a change keeps the promise of the ID ledger: an ID that was ever assigned never takes a new meaning.
  #
  # It compares the ID ledger and the data of the head (the working tree) with those of a base revision:
  #
  # a. every record in the head data has a ledger line with its key;
  # b. no ledger line is removed;
  # c. a line only changes its key, and only when its record is in both the base and the head data, i.e. was renamed;
  # d. a new ID is above every ID of its kind in the base ledger, or for a category, above every child of its parent,
  #    so it cannot have been used before.
  #
  # When the base has no ledger yet, only rule a applies.
  class IdLedgerCheck
    LABELS = {
      "values" => "value",
      "attributes" => "attribute",
      "categories" => "category",
      "return_reasons" => "return reason",
      "disclosures" => "disclosure",
    }.freeze

    # The ID ledgers and the data of the working tree.
    class WorkingTree
      def initialize(data_path)
        @data_path = data_path
      end

      def ledger(type) = IdLedger.load(type, directory: File.join(@data_path, "ids"))

      def records(type) = IdLedger.records_in_data(type, data_path: @data_path)
    end

    # The ID ledgers and the data of a git revision.
    class Revision
      attr_reader :sha

      # @param revision [String] Any git revision, e.g. `HEAD^1`.
      # @param repo_root [String] The root of the git repository.
      # @raise [ArgumentError] If the revision cannot be read.
      def initialize(revision, repo_root:)
        @repo_root = repo_root
        sha, status = git("rev-parse", "--verify", "--quiet", "#{revision}^{commit}")
        @sha = sha.strip
        return if status.success?

        raise ArgumentError, "Cannot read the base revision #{revision}. Pass one with --base, or fetch more history " \
          "(in GitHub Actions, check out with `fetch-depth: 2`)."
      end

      # @return [IdLedger, nil] The type's ledger, or nil if the revision has none.
      def ledger(type)
        path = "data/ids/#{type}.tsv"
        text = show(path)
        text && IdLedger.parse(type, text, source: "#{@sha[0, 12]}:#{path}")
      end

      def records(type)
        paths = if type == "categories"
          git("ls-tree", "--name-only", @sha, "--", "data/categories/").first.split("\n").grep(/\.yml\z/)
        else
          ["data/#{IdLedger::DATA_FILES.fetch(type)}"]
        end
        IdLedger.records_in_yaml(type, paths.filter_map { show(_1) })
      end

      private

      def show(path)
        text, status = git("show", "#{@sha}:#{path}")
        text.force_encoding(Encoding::UTF_8) if status.success?
      end

      def git(*args)
        stdout, _stderr, status = Open3.capture3("git", *args, chdir: @repo_root, binmode: true)
        [stdout, status]
      end
    end

    # @param base [#ledger, #records] The base: a {Revision}.
    # @param head [#ledger, #records] The head: a {WorkingTree}.
    def initialize(base:, head:)
      @base = base
      @head = head
    end

    # @return [Array<String>] What the check skipped, and why.
    def notes
      errors
      @notes
    end

    # @return [Array<String>] Each problem, with how to fix it.
    def errors
      return @errors if @errors

      @notes = []
      @errors = IdLedger::TYPES.flat_map { |type| errors_for(type) }
    end

    private

    def errors_for(type)
      head_ledger = @head.ledger(type)
      head_records = @head.records(type)
      errors = missing_or_outdated_lines(type, head_ledger, head_records)

      base_ledger = @base.ledger(type)
      if base_ledger.nil?
        @notes << "The base has no data/ids/#{type}.tsv yet, so only checked that every #{LABELS[type]} has its line."
        return errors
      end

      head_ids = head_records.to_set(&:first)
      errors + changed_lines(type, base_ledger, head_ledger, head_ids) + unassignable_ids(type, base_ledger, head_ledger)
    rescue IdLedger::ParseError => e
      [e.message]
    end

    # Rule a.
    def missing_or_outdated_lines(type, head_ledger, head_records)
      head_records.filter_map do |id, key|
        line = head_ledger[id]
        if line.nil?
          "#{file(type)} has no line for #{LABELS[type]} #{id} (`#{key}`). Run `bin/product_taxonomy sync_id_ledger` " \
            "in dev/ to add it."
        elsif line.key != key
          "#{LABELS[type].capitalize} #{id} is `#{key}` in the data but `#{line.key}` in #{file(type)}. If it was " \
            "renamed, run `bin/product_taxonomy sync_id_ledger` in dev/ to update its line. If it is a different " \
            "#{LABELS[type]}, give it a new ID instead: an ID never changes meaning."
        end
      end
    end

    # Rules b and c.
    def changed_lines(type, base_ledger, head_ledger, head_ids)
      base_ledger.lines.filter_map do |base_line|
        id = base_line.id
        line = head_ledger[id]
        if line.nil?
          "#{file(type)} lost the line #{base_line.to_s.inspect}. Lines stay after their records are removed, so " \
            "that their IDs are never used again. Restore the line."
        elsif line.introduced_in != base_line.introduced_in
          "#{file(type)} changed the version of ID #{id}. A line's version never changes: restore " \
            "#{base_line.to_s.inspect}."
        elsif line.key == base_line.key
          nil
        elsif !head_ids.include?(id)
          "#{file(type)} changed the key of ID #{id}, which is not in the data. The line of a removed " \
            "#{LABELS[type]} never changes: restore #{base_line.to_s.inspect}."
        elsif !base_data_ids(type).include?(id)
          "#{LABELS[type].capitalize} #{id} was `#{base_line.key}` before it was removed, and is back as " \
            "`#{line.key}`. A removed #{LABELS[type]} can come back with its ID, but a different one never takes it: " \
            "give `#{line.key}` a new ID, and restore #{base_line.to_s.inspect} in #{file(type)}."
        end
      end
    end

    # Rule d.
    def unassignable_ids(type, base_ledger, head_ledger)
      (head_ledger.ids - base_ledger.ids).filter_map do |id|
        next if base_ledger.assignable?(id)

        line = head_ledger[id]
        if type == "categories"
          parent_id = id.rpartition("-").first
          highest = "#{parent_id}-#{base_ledger.highest_child_number(parent_id)}"
          "Category #{id} (`#{line.key}`) is new, but #{parent_id} already had a child #{highest}. The IDs of " \
            "removed categories are never used again, so new children of #{parent_id} take IDs above #{highest}: " \
            "`bin/product_taxonomy add_category` picks the next one."
        else
          "#{LABELS[type].capitalize} #{id} (`#{line.key}`) is new, but #{file(type)} already goes up to " \
            "#{base_ledger.max_id}. IDs up to there may have been used before, so new IDs start at " \
            "#{base_ledger.max_id + 1}: the add commands pick the next one."
        end
      end
    end

    def base_data_ids(type)
      (@base_data_ids ||= {})[type] ||= @base.records(type).to_set(&:first)
    end

    def file(type) = "data/ids/#{type}.tsv"
  end
end
