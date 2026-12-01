# frozen_string_literal: true

require "yaml-schema/runtime"

module YAMLSchema
  VERSION = "1.3.0"

  class Pointer
    include Enumerable

    class Exception < StandardError; end
    class FormatError < Exception; end

    def initialize path
      @path = Pointer.parse path
    end

    def each(&block); @path.each(&block); end

    def eval object
      Pointer.eval @path, object
    end
    alias :[] :eval

    ESC = {'^/' => '/', '^^' => '^', '~0' => '~', '~1' => '/'} # :nodoc:

    def self.[] path, object
      eval parse(path), object
    end

    def self.eval list, object # :nodoc:
      object = object.children.first if object.document?

      list.inject(object) { |o, part|
        return nil unless o

        if o.sequence?
          raise IndexError unless part =~ /\A(?:\d|[1-9]\d+)\Z/
          o.children.fetch(part.to_i)
        else
          o.children.each_slice(2) do |key, value|
            if key.value == part
              break value
            end
          end
        end
      }
    end

    def self.parse path
      return [''] if path == '/'
      return []   if path == ''

      unless path.start_with? '/'
        raise FormatError, "Pointer should start with a slash"
      end

      parts = path.sub(/^\//, '').split(/(?<!\^)\//).each { |part|
        part.gsub!(/\^[\/^]|~[01]/) { |m| ESC[m] }
      }

      parts.push("") if path[-1] == '/'
      parts
    end
  end

  class Validator
    include Runtime

    class Exception < StandardError; end
    class UnexpectedType < Exception; end
    class UnexpectedProperty < Exception; end
    class UnexpectedTag < Exception; end
    class UnexpectedValue < Exception; end
    class UnexpectedAlias < Exception; end
    class InvalidSchema < Exception; end
    class InvalidString < Exception; end
    class InvalidPattern < Exception; end
    class MissingRequiredField < Exception; end

    Valid = Struct.new(:exception).new.freeze

    ##
    # Given a particular schema, validate that the node conforms to the
    # schema. Raises an exception if it is invalid
    def self.validate schema, node, aliases: true
      INSTANCE.validate schema, node, aliases: aliases
    end

    module NodeInfo # :nodoc:
      def self.read_tag node
        node.tag
      end
    end

    def initialize node_info = NodeInfo
      @node_info = node_info
    end

    INSTANCE = new.freeze

    VALID_TYPES = %w[object array string integer float boolean null date time symbol].freeze
    KEY_TYPES = %w[string symbol].freeze

    ##
    # Whether a +propertyNames+ schema lets keys that aren't listed in
    # +properties+ be Symbols.
    def self.symbol_keys? key_schema
      !!key_schema && Array(key_schema["type"]).include?("symbol")
    end

    ##
    # How a property name is written in error messages.
    def self.name_dump name
      Symbol === name ? name.inspect : name.dump
    end

    ##
    # Given a particular schema, validate that the node conforms to the
    # schema. Raises an exception if it is invalid
    def validate schema, node, aliases: true
      validate_schema!(schema)
      val = _validate(schema["type"], schema, node, Valid, {}, [], aliases)
      if val.exception
        raise val
      else
        true
      end
    end

    ##
    # Given a particular schema, validate that the node conforms to the
    # schema. Returns an error object if the node is invalid, otherwise false.
    def invalid? schema, node, aliases: true
      validate_schema!(schema)
      res = _validate(schema["type"], schema, node, Valid, {}, [], aliases)
      if Valid == res
        false
      else
        res
      end
    end

    ##
    # Validates a schema definition, raising InvalidSchema if it is malformed.
    def validate_schema! schema, path = ""
      raise InvalidSchema, "schema must be a Hash#{_sp path}" unless Hash === schema

      type = schema["type"]
      raise InvalidSchema, "schema must have a \"type\" key#{_sp path}" unless type

      types = Array === type ? type : [type]
      types.each do |t|
        raise InvalidSchema, "type must be a String, got #{t.class}#{_sp path}" unless String === t
        raise InvalidSchema, "unknown type #{t.dump}#{_sp path}" unless VALID_TYPES.include?(t)
      end

      if schema["tag"]
        raise InvalidSchema, "\"tag\" must be a String#{_sp path}" unless String === schema["tag"]
      end

      if schema["pattern"]
        raise InvalidSchema, "\"pattern\" must be a Regexp#{_sp path}" unless Regexp === schema["pattern"]
      end

      types.each do |t|
        case t
        when "object"
          _validate_object_schema(schema, path)
        when "array"
          _validate_array_schema(schema, path)
        else
          _validate_scalar_schema(schema, path)
        end
      end
    end

    private

    def _sp path
      path.empty? ? "" : " at #{path}"
    end

    def _validate_object_schema schema, path
      if schema["properties"]
        raise InvalidSchema, "\"properties\" must be a Hash#{_sp path}" unless Hash === schema["properties"]
        schema["properties"].each do |key, sub|
          raise InvalidSchema, "property name must be a String or Symbol#{_sp path}" unless String === key || Symbol === key
          validate_schema!(sub, "#{path}/#{key}")
        end
      elsif schema["items"]
        # items-based object (homogeneous key-value)
      else
        raise InvalidSchema, "objects must specify \"items\" or \"properties\"#{_sp path}"
      end

      if schema["items"] && !schema["properties"]
        raise InvalidSchema, "\"items\" must be a Hash#{_sp path}" unless Hash === schema["items"]
        validate_schema!(schema["items"], "#{path}/items")
      end

      if schema["additionalProperties"]
        raise InvalidSchema, "\"additionalProperties\" must be a Hash#{_sp path}" unless Hash === schema["additionalProperties"]
        validate_schema!(schema["additionalProperties"], "#{path}/additionalProperties")
      end

      if schema["propertyNames"]
        raise InvalidSchema, "\"propertyNames\" must be a Hash#{_sp path}" unless Hash === schema["propertyNames"]
        if (key_types = schema["propertyNames"]["type"])
          validate_schema!(schema["propertyNames"], "#{path}/propertyNames")
          unless (Array(key_types) - KEY_TYPES).empty?
            raise InvalidSchema, "propertyNames type must be \"string\" or \"symbol\"#{_sp path}"
          end
        end
      end

      if schema["required"]
        raise InvalidSchema, "\"required\" must be an Array#{_sp path}" unless Array === schema["required"]
        schema["required"].each do |r|
          raise InvalidSchema, "\"required\" entries must be Strings or Symbols#{_sp path}" unless String === r || Symbol === r
        end
      end
    end

    def _validate_array_schema schema, path
      if schema["items"]
        raise InvalidSchema, "\"items\" must be a Hash#{_sp path}" unless Hash === schema["items"]
        validate_schema!(schema["items"], "#{path}/items")
      elsif schema["prefixItems"]
        raise InvalidSchema, "\"prefixItems\" must be an Array#{_sp path}" unless Array === schema["prefixItems"]
        schema["prefixItems"].each_with_index do |sub, i|
          validate_schema!(sub, "#{path}/prefixItems/#{i}")
        end
      else
        raise InvalidSchema, "arrays must specify \"items\" or \"prefixItems\"#{_sp path}"
      end

      if schema["minItems"]
        raise InvalidSchema, "\"minItems\" must be an Integer#{_sp path}" unless Integer === schema["minItems"]
      end

      if schema["maxItems"]
        raise InvalidSchema, "\"maxItems\" must be an Integer#{_sp path}" unless Integer === schema["maxItems"]
      end
    end

    def _validate_scalar_schema schema, path
      if schema["minLength"]
        raise InvalidSchema, "\"minLength\" must be an Integer#{_sp path}" unless Integer === schema["minLength"]
      end

      if schema["maxLength"]
        raise InvalidSchema, "\"maxLength\" must be an Integer#{_sp path}" unless Integer === schema["maxLength"]
      end
    end

    def _validate type, schema, node, valid, aliases, path, allow_aliases
      return valid if valid.exception

      if node.anchor
        if node.alias?
          raise UnexpectedAlias unless allow_aliases
          node = aliases[node.anchor]
        else
          aliases[node.anchor] = node
        end
      end

      tag = @node_info.read_tag(node)

      if Array === type
        v = valid
        type.each do |t|
          v = _validate t, schema, node, valid, aliases, path, allow_aliases
          unless v.exception
            break
          end
        end
        valid = v
        return valid
      end

      if type == "object"
        if tag != schema["tag"]
          if schema["tag"]
            if node.tag
              return make_error UnexpectedTag, "expected tag #{schema["tag"].dump}, but got #{node.tag.dump}", path
            else
              return make_error UnexpectedTag, "expected tag #{schema["tag"].dump}, but none specified", path
            end
          else
            return make_error UnexpectedTag, "expected no tag, but got #{node.tag.dump}", path
          end
        end
      else
        if tag
          return make_error UnexpectedTag, "expected no tag, but got #{node.tag.dump}", path
        end
      end

      case type
      when "object"
        unless node.mapping?
          return make_error UnexpectedType, "expected Mapping, got #{node.class.name.dump}", path
        end
        if schema["properties"]
          properties = schema["properties"].dup
          key_restriction = schema["propertyNames"] || {}
          node.children.each_slice(2) do |key, val|
            sym = symbol_key(key)
            valid = _validate(sym ? "symbol" : "string", key_restriction, key, valid, aliases, path, allow_aliases)

            return valid if valid.exception

            sub_schema = properties.delete(sym || key.value) {
              if !schema["additionalProperties"]
                return make_error UnexpectedProperty, "unknown property #{key.value.dump}", path + [key.value]
              elsif sym && !Validator.symbol_keys?(schema["propertyNames"])
                return make_error UnexpectedValue, "expected string, got symbol", path
              else
                schema["additionalProperties"]
              end
            }

            valid = _validate(sub_schema["type"], sub_schema, val, valid, aliases, path + [key.value], allow_aliases)

            return valid if valid.exception
          end

          if schema["required"]
            missing_fields = properties.keys & schema["required"]
            unless missing_fields.empty?
              return make_error MissingRequiredField, "missing fields #{missing_fields.map { |f| Validator.name_dump(f) }.join(" ")}", path
            end
          end
        else
          if schema["items"]
            sub_schema = schema["items"]
            symbol_keys = Validator.symbol_keys?(schema["propertyNames"])
            node.children.each_slice(2) do |key, val|
              key_type = symbol_keys && symbol_key(key) ? "symbol" : "string"
              valid = _validate(key_type, {}, key, valid, aliases, path, allow_aliases)
              return valid if valid.exception
              valid = _validate(sub_schema["type"], sub_schema, val, valid, aliases, path + [key.value], allow_aliases)
              return valid if valid.exception
            end
          else
            raise InvalidSchema, "objects must specify items or properties"
          end
        end
      when "array"
        unless node.sequence?
          return make_error UnexpectedType, "expected Sequence, got #{node.class.name.dump}", path
        end

        if schema["maxItems"] && node.children.length > schema["maxItems"]
          return make_error UnexpectedValue, "expected maximum #{schema["maxItems"]} items, but found #{node.children.length}", path
        end

        if schema["minItems"] && node.children.length < schema["minItems"]
          return make_error UnexpectedValue, "expected minimum #{schema["minItems"]} items, but found #{node.children.length}", path
        end

        if schema["items"]
          node.children.each_with_index { |item, i|
            sub_schema = schema["items"]
            valid = _validate sub_schema["type"], sub_schema, item, valid, aliases, path + [i], allow_aliases
          }
        elsif schema["prefixItems"]
          # Items beyond the end of prefixItems are not validated
          node.children.first(schema["prefixItems"].length).each_with_index { |item, i|
            sub_schema = schema["prefixItems"][i]
            valid = _validate sub_schema["type"], sub_schema, item, valid, aliases, path + [i], allow_aliases
          }
        else
          raise NotImplementedError
        end
      else
        unless node.scalar?
          return make_error UnexpectedType, "expected Scalar, got #{node.class.name.dump}", path
        end

        if type == "string"
          unless node.quoted || node.tag == "!str"
            type = extract_type(node.value)

            if type != :string
              return make_error UnexpectedValue, "expected string, got #{type}", path
            end
          end

          if schema["maxLength"] && node.value.bytesize > schema["maxLength"]
            return make_error InvalidString, "expected string length to be <= #{schema["maxLength"]}", path
          end

          if schema["minLength"] && node.value.bytesize < schema["minLength"]
            return make_error InvalidString, "expected string length to be >= #{schema["minLength"]}", path
          end

          if schema["pattern"] && !(node.value.match?(schema["pattern"]))
            return make_error InvalidPattern, "expected string '#{node.value.dump}' to match #{schema["pattern"]}", path
          end
        else
          if node.quoted
            return make_error UnexpectedValue, "expected #{type}, got string", path
          end

          if type == "null"
            unless node.value == ""
              return make_error UnexpectedValue, "expected empty string, got #{node.value.dump}", path
            end
          else
            if schema["pattern"] && !(node.value.match?(schema["pattern"]))
              return make_error InvalidPattern, "expected '#{node.value.dump}' to match #{schema["pattern"]}", path
            end

            case type
            when "boolean"
              unless node.value == "false" || node.value == "true"
                return make_error UnexpectedValue, "expected 'true' or 'false' for boolean", path
              end
            when "integer", "float", "time", "date", "symbol"
              found_type = extract_type(node.value)
              unless found_type == type.to_sym
                return make_error UnexpectedValue, "expected #{type}, got #{found_type}", path
              end
            else
              raise "unknown type #{schema["type"]}"
            end
          end
        end
      end

      valid
    end
  end
end

require "yaml-schema/compiler"
