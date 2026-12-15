require "test_helper"

# Keeps the manual in step with the code: every endpoint and section must be in
# the TOC, and every field of every model reachable from an endpoint must be
# listed under that model's section.
class DocsTest < SteamApiClient::Test
  DOCS = File.expand_path("../../docs/USAGE.md", __dir__)

  def docs = @docs ||= File.read(DOCS)

  def model_classes
    @model_classes ||= SteamApiClient::Endpoints::ALL.values
      .flat_map { |endpoint| models_in(endpoint.returns) }
      .uniq
      .sort_by(&:name)
  end

  def models_in(type, seen = {})
    case type
    when Array
      models_in(type.first, seen)
    when Class
      return [] unless type.respond_to?(:fields)
      return [] if seen[type]

      seen[type] = true
      [type] + type.fields.values.flat_map { |field| models_in(field.type, seen) }
    else
      []
    end
  end

  def section_for(model)
    docs[/^#### `#{Regexp.escape(model.name)}`\n(.*?)(?=^#### |^## |\z)/m, 1]
  end

  def test_toc_lists_every_endpoint_and_section
    SteamApiClient::Endpoints::ALL.each_key do |name|
      assert_includes docs, "[`#{name}`](##{name})"
      assert_includes docs, "#### `#{name}`"
    end

    %w[configuration calling-an-endpoint endpoints players apps results errors retrying limits-and-caveats model-fields].each do |anchor|
      assert_includes docs, "(##{anchor})"
    end
  end

  def test_lists_every_field_of_every_model_reachable_from_an_endpoint
    model_classes.each do |model|
      section = section_for(model)
      refute_nil section, "docs/USAGE.md has no section for #{model.name}"

      model.fields.each_key do |field|
        assert_includes section, "`#{field}`", "#{model.name} field #{field} is missing from docs/USAGE.md"
      end
    end
  end
end
