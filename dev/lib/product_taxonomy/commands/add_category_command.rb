# frozen_string_literal: true

module ProductTaxonomy
  class AddCategoryCommand < Command
    def initialize(options)
      super
      load_taxonomy
      @name = options[:name]
      @parent_id = options[:parent_id]
      @id = options[:id]
      # New categories inherit ancestor return reasons unless the caller opts out.
      @inherits_return_reasons = options.fetch(:inherits_return_reasons, true)
    end

    def execute
      create_category!
      update_data_files!
    end

    private

    def create_category!
      parent = Category.find_by!(id: @parent_id)
      # `:inherit` copies reasons from the closest defining ancestor at load time; an empty list defines its own.
      @new_category = Category.new(
        id: @id || parent.next_child_id(id_ledger("categories")),
        name: @name,
        return_reasons: @inherits_return_reasons ? :inherit : [],
        parent:,
      )
      begin
        @new_category.validate!(:create)
      rescue ActiveModel::ValidationError => e
        raise ActiveModel::ValidationError.new(e.model), "Failed to create category: #{e.message}"
      end
      check_id_is_unused!(parent) if @id

      parent.add_child(@new_category)
      Category.add(@new_category)
      # A category that comes back with its old ID keeps its line.
      unless id_ledger("categories").include?(@new_category.id)
        record_id("categories", @new_category.id, @new_category.name)
      end
      # `load_from_source` resolves inheritance for the full tree; do it here too so the in-process dump/docs below see
      # the inherited reasons for the category we just added.
      @new_category.resolve_return_reasons
      logger.info("Created category `#{@new_category.name}` with id=`#{@new_category.id}`")
    end

    def update_data_files!
      DumpCategoriesCommand.new(verticals: [@new_category.root.id]).execute
      write_id_ledgers
      SyncEnLocalizationsCommand.new(targets: "categories").execute
      GenerateDocsCommand.new({}).execute
    end

    # An ID given with `--id` must be new, or belong to a removed category with the same name that comes back: the ID
    # of a removed category never moves to another one. A new ID must also be above the IDs that the other children of
    # its parent have had, since an ID in a gap may have been used before.
    def check_id_is_unused!(parent)
      ledger = id_ledger("categories")
      line = ledger[@id]
      return if line ? line.key == @name : ledger.assignable?(@id)

      reason = if line
        "was used by `#{line.key}`"
      else
        parent_id = @id.rpartition("-").first
        "is not above #{parent_id}-#{ledger.highest_child_number(parent_id)}, the highest ID that a child of " \
          "#{parent_id} has had"
      end
      raise "Category ID #{@id} #{reason}, and IDs are never reused. Leave out --id to use " \
        "#{parent.next_child_id(ledger)}."
    end
  end
end
