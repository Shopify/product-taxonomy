# frozen_string_literal: true

require "fileutils"
require "yaml"

module ProductTaxonomy
  # The permanent record of every ID ever assigned, kept in one TSV file per record type in `data/ids/`.
  #
  # Each line holds an ID, the key of the record it was assigned to and the version the ID first appeared in. Lines
  # are never deleted: removing a record from the data leaves its line in place, so its ID is never handed out again.
  # A removed record may come back with its old ID, but a different record never takes it.
  class IdLedger
    HEADER = "id\tkey\tintroduced_in"

    # The field that each type of record uses as its key. Disclosures use their `public_id`, the stable slug that the
    # data file promises never to change; they have no friendly ID.
    KEY_FIELDS = {
      "values" => "friendly_id",
      "attributes" => "friendly_id",
      "categories" => "name",
      "return_reasons" => "friendly_id",
      "disclosures" => "public_id",
    }.freeze
    TYPES = KEY_FIELDS.keys.freeze

    # The data file of each type of record, relative to the data directory. Categories are split across the files in
    # `categories/`.
    DATA_FILES = {
      "values" => "values.yml",
      "attributes" => "attributes.yml",
      "return_reasons" => "return_reasons.yml",
      "disclosures" => "disclosures.yml",
    }.freeze

    INTEGER_ID_FORMAT = /\A[1-9]\d*\z/
    CATEGORY_ID_FORMAT = /\A[a-z]{2}(-\d+)*\z/
    VERSION_FORMAT = /\A[a-zA-Z0-9.-]+\z/

    ParseError = Class.new(StandardError)

    Line = Struct.new(:id, :key, :introduced_in) do
      def to_s = "#{id}\t#{key}\t#{introduced_in}"
    end

    class << self
      # @return [String] The directory that holds the ledger files.
      def directory = File.join(ProductTaxonomy.data_path, "ids")

      # @param type [String] One of {TYPES}.
      # @return [String] The path of the type's ledger file.
      def path(type, directory: self.directory) = File.join(directory, "#{type}.tsv")

      # @return [String] The contents of the VERSION file, which new ledger lines record as their `introduced_in`.
      def current_version = File.read(File.expand_path("../VERSION", ProductTaxonomy.data_path)).strip

      # Read a type's ledger file. Data without a ledger reads as an empty ledger.
      #
      # @param type [String] One of {TYPES}.
      # @param directory [String] The directory that holds the ledger files.
      # @return [IdLedger]
      # @raise [ParseError] If the file is not a well-formed ledger.
      def load(type, directory: self.directory)
        path = path(type, directory:)
        File.exist?(path) ? parse(type, File.read(path), source: path) : new(type)
      end

      # The ID and key of each record in the data files.
      #
      # @param type [String] One of {TYPES}.
      # @param data_path [String] The data directory.
      # @return [Array<Array(Integer, String)>, Array<Array(String, String)>]
      def records_in_data(type, data_path: ProductTaxonomy.data_path)
        paths = if type == "categories"
          Dir[File.join(data_path, "categories", "*.yml")].sort
        else
          [File.join(data_path, DATA_FILES.fetch(type))]
        end
        records_in_yaml(type, paths.map { File.read(_1) })
      end

      # The ID and key of each record in the contents of a type's data files.
      #
      # @param type [String] One of {TYPES}.
      # @param texts [Array<String>] The contents of the data files.
      # @return [Array<Array(Integer, String)>, Array<Array(String, String)>]
      def records_in_yaml(type, texts)
        texts.flat_map do |text|
          records = YAML.safe_load(text) || []
          records = records.fetch("base_attributes") if type == "attributes"
          records.map { |record| [record.fetch("id"), record.fetch(KEY_FIELDS.fetch(type))] }
        end
      end

      # @param type [String] One of {TYPES}.
      # @param text [String] The contents of a ledger file.
      # @param source [String] Where the text comes from, for error messages.
      # @return [IdLedger]
      # @raise [ParseError] If the text is not a well-formed ledger, or lists an ID twice.
      def parse(type, text, source:)
        header, *rows = text.split("\n", -1)
        raise ParseError, "#{source}: the first line must be #{HEADER.inspect}" unless header == HEADER
        raise ParseError, "#{source}: the file must end with a line break" unless rows.pop == ""

        ledger = new(type)
        rows.each.with_index(2) do |row, line_number|
          id, key, introduced_in, *rest = row.split("\t", -1)
          parsed_id = parse_id(type, id)
          unless parsed_id && valid_key?(key) && introduced_in&.match?(VERSION_FORMAT) && rest.empty?
            raise ParseError, "#{source}:#{line_number}: expected `id<TAB>key<TAB>introduced_in`, got #{row.inspect}"
          end
          raise ParseError, "#{source}:#{line_number}: ID #{id} is listed twice" if ledger.include?(parsed_id)

          ledger.add(parsed_id, key, introduced_in)
        end
        ledger
      end

      # Keys are stored in a TSV file, so they must not contain tabs or line breaks.
      def valid_key?(key) = key.is_a?(String) && !key.empty? && !key.match?(/[\t\r\n]/)

      private

      def parse_id(type, id)
        if type == "categories"
          id if id&.match?(CATEGORY_ID_FORMAT)
        elsif id&.match?(INTEGER_ID_FORMAT)
          id.to_i
        end
      end
    end

    attr_reader :type

    # @param type [String] One of {TYPES}.
    def initialize(type)
      raise ArgumentError, "Unknown ID ledger type: #{type}" unless KEY_FIELDS.key?(type)

      @type = type
      @lines = {}
    end

    # @return [Line, nil] The line of an ID.
    def [](id) = @lines[id]

    def include?(id) = @lines.key?(id)

    # @return [Array<Integer, String>] The IDs, in the order they were added.
    def ids = @lines.keys

    # @return [Array<Line>] The lines, in the order they were added.
    def lines = @lines.values

    def size = @lines.size

    # Add a line for an ID that is not in the ledger yet.
    #
    # @return [Line] The new line.
    # @raise [ArgumentError] If the ID is already in the ledger, or the key cannot be stored.
    def add(id, key, introduced_in)
      raise ArgumentError, "#{type} ID #{id} is already in the ID ledger" if include?(id)

      @max_id = @highest_child_numbers = nil
      @lines[id] = Line.new(id, checked_key(key), introduced_in)
    end

    # @return [Integer] The highest ID in a ledger of integer IDs, or 0 if it is empty.
    def max_id = @max_id ||= ids.max || 0

    # @param parent_id [String] The ID of a category.
    # @return [Integer] The highest number that a child of the category has in the ledger, e.g. 5 for `aa-1-5`, or 0.
    def highest_child_number(parent_id) = highest_child_numbers.fetch(parent_id, 0)

    # The ID for a new record with an integer ID: one above every ID in the ledger and in the data, so that the ID of a
    # removed record is never handed out again.
    #
    # @param live_ids [Array<Integer>] The IDs in the data.
    # @return [Integer]
    def next_id(live_ids) = [max_id, live_ids.max || 0].max + 1

    # The ID for a new child of a category: one above every child ID of the category in the ledger and in the data.
    #
    # @param parent_id [String] The ID of the category.
    # @param live_child_ids [Array<String>] The IDs of the category's children in the data.
    # @return [String]
    def next_child_id(parent_id, live_child_ids)
      highest = [highest_child_number(parent_id), *live_child_ids.map { child_number(_1) }].max
      "#{parent_id}-#{highest + 1}"
    end

    # Whether an ID that the ledger does not list may be given to a new record. It must be above every ID in the
    # ledger, or for a category, above every child of its parent: an ID in a gap may have been used before. A new
    # top-level category only needs an ID that is not in the ledger.
    #
    # @param id [Integer, String]
    def assignable?(id)
      return id > max_id unless categories?

      parent_id, _, number = id.rpartition("-")
      parent_id.empty? ? !include?(id) : number.to_i > highest_child_number(parent_id)
    end

    # Add a line for each record that the ledger is missing, and update the key of each record that was renamed. The
    # lines of IDs that are not in the data stay as they are, so removed IDs stay taken.
    #
    # @param records [Array<Array(Integer, String)>, Array<Array(String, String)>] The ID and key of each record in
    #   the data, as returned by {.records_in_data}.
    # @param introduced_in [String] The version to record for new lines.
    # @return [Array(Integer, Integer)] The number of lines added, and the number of keys updated.
    def sync(records, introduced_in)
      added = renamed = 0
      records.each do |id, key|
        if (line = self[id]).nil?
          add(id, key, introduced_in)
          added += 1
        elsif line.key != key
          line.key = checked_key(key)
          renamed += 1
        end
      end
      [added, renamed]
    end

    # The contents of the ledger file. Integer IDs are sorted numerically, and category IDs segment by segment, so
    # that `aa-1-9` comes before `aa-1-10` and every category comes right before its descendants.
    #
    # @return [String]
    def to_tsv
      sorted = lines.sort_by { |line| categories? ? category_sort_key(line.id) : line.id }
      [HEADER, *sorted].join("\n") + "\n"
    end

    # Write the ledger to its file in {directory}.
    def write
      FileUtils.mkdir_p(self.class.directory)
      File.write(self.class.path(type), to_tsv)
    end

    private

    def categories? = type == "categories"

    def category_sort_key(id) = id.split("-").then { |letters, *numbers| [letters, *numbers.map(&:to_i)] }

    def child_number(id) = id.rpartition("-").last.to_i

    def highest_child_numbers
      @highest_child_numbers ||= ids.each_with_object({}) do |id, highest|
        parent_id = id.rpartition("-").first
        highest[parent_id] = [highest.fetch(parent_id, 0), child_number(id)].max unless parent_id.empty?
      end
    end

    def checked_key(key)
      return key if self.class.valid_key?(key)

      raise ArgumentError, "Cannot record #{key.inspect} in the #{type} ID ledger: keys must not be empty or contain " \
        "tabs or line breaks"
    end
  end
end
