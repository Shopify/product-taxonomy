# frozen_string_literal: true

require "fileutils"

module ProductTaxonomy
  # The permanent record of every ID ever assigned, kept in one TSV file per record type in `data/ids/`.
  #
  # Each line holds an ID, the key of the record it was assigned to and the version the ID first appeared in. Lines
  # are never deleted: removing a record from the data leaves its line in place, so its ID is never handed out again.
  # A removed record may come back with its old ID, but a different record never takes it.
  class IdLedger
    HEADER = "id\tkey\tintroduced_in"

    # The field that each type of record uses as its key.
    KEY_FIELDS = {
      "values" => "friendly_id",
      "attributes" => "friendly_id",
      "categories" => "name",
      "return_reasons" => "friendly_id",
      "disclosures" => "public_id",
    }.freeze
    TYPES = KEY_FIELDS.keys.freeze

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
      def path(type) = File.join(directory, "#{type}.tsv")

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

      @lines[id] = Line.new(id, checked_key(key), introduced_in)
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

    def checked_key(key)
      return key if self.class.valid_key?(key)

      raise ArgumentError, "Cannot record #{key.inspect} in the #{type} ID ledger: keys must not be empty or contain " \
        "tabs or line breaks"
    end
  end
end
