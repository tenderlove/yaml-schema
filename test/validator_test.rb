require "minitest/autorun"
require "yaml-schema"
require "psych"
require "date"

module YAMLSchema
  class Validator
    class ErrorTest < Minitest::Test
      def test_pattern_symbol
        ast = Psych.parse(Psych.dump({ "foo" => :foo }))

        assert_raises InvalidPattern do
          Validator.validate({
            "type" => "object",
            "properties" => {
              "foo" => {
                "type" => "symbol",
                "pattern" => /\A:bar\z/
              },
            },
          }, ast.children.first)
        end
      end

      def test_pattern_time
        ast = Psych.parse(Psych.dump({ "foo" => Time.now }))

        assert_raises InvalidPattern do
          Validator.validate({
            "type" => "object",
            "properties" => {
              "foo" => {
                "type" => "time",
                "pattern" => /\Ayay\z/
              },
            },
          }, ast.children.first)
        end
      end

      def test_pattern_null
        ast = Psych.parse(Psych.dump({ "foo" => nil }))

        assert Validator.validate({
          "type" => "object",
          "properties" => {
            "foo" => {
              "type" => "null",
              "pattern" => /\Anotnull\z/
            },
          },
        }, ast.children.first)
      end

      def test_pattern_float
        ast = Psych.parse(Psych.dump({ "foo" => 1.2 }))

        assert_raises InvalidPattern do
          Validator.validate({
            "type" => "object",
            "properties" => {
              "foo" => {
                "type" => "float",
                "pattern" => /\A1\.3\z/
              },
            },
          }, ast.children.first)
        end
      end

      def test_pattern_boolean
        yaml = "---\n foo: true"
        ast = Psych.parse(yaml)

        assert_raises InvalidPattern do
          Validator.validate({
            "type" => "object",
            "properties" => {
              "foo" => {
                "type" => "boolean",
                "pattern" => /\Atru\z/
              },
            },
          }, ast.children.first)
        end
      end

      def test_pattern_date
        yaml = "---\n foo: 2025-11-19"

        ast = Psych.parse(yaml)
        assert Validator.validate({
          "type" => "object",
          "properties" => {
            "foo" => {
              "type" => "date",
              "pattern" => /\A2025-11-19\z/
            },
          },
        }, ast.children.first)

        assert_raises InvalidPattern do
          Validator.validate({
            "type" => "object",
            "properties" => {
              "foo" => {
                "type" => "date",
                "pattern" => /\A2025-11-20\z/
              },
            },
          }, ast.children.first)
        end
      end

      def test_accept_non_strings
        [Float::INFINITY, -Float::INFINITY, Float::NAN].each do |v|
          ast = Psych.parse(Psych.dump({ "foo" => v }))
          assert Validator.validate({
            "type" => "object",
            "properties" => {
              "foo" => { "type" => "float" },
            },
          }, ast.children.first)
        end

        ast = Psych.parse(Psych.dump({ "foo" => Time.now }))
        assert Validator.validate({
          "type" => "object",
          "properties" => {
            "foo" => { "type" => "time" },
          },
        }, ast.children.first)

        ast = Psych.parse(Psych.dump({ "foo" => Date.today }))
        assert Validator.validate({
          "type" => "object",
          "properties" => {
            "foo" => { "type" => "date" },
          },
        }, ast.children.first)

        ast = Psych.parse(Psych.dump({ "foo" => :foo }))
        assert Validator.validate({
          "type" => "object",
          "properties" => {
            "foo" => { "type" => "symbol" },
          },
        }, ast.children.first)
      end

      def test_reject_non_strings
        [Float::INFINITY, -Float::INFINITY, Float::NAN, Time.now, Date.today, :foo].each do |v|
          ast = Psych.parse(Psych.dump({ "foo" => v }))
          assert_raises UnexpectedValue do
            Validator.validate({
              "type" => "object",
              "properties" => {
                "foo" => { "type" => "string" },
              },
            }, ast.children.first)
          end
        end
      end

      def test_property_max_length
        ast = Psych.parse("---\n  hello: world")
        assert_raises InvalidString do
          Validator.validate({
            "type" => "object",
            "properties" => {
              "hello" => { "type" => "string" },
            },
            "propertyNames" => {
              "maxLength" => 4
            },
            "items" => { "type" => "string" },
          }, ast.children.first)
        end

        assert Validator.validate({
          "type" => "object",
          "properties" => {
            "hello" => { "type" => "string" },
          },
          "maxPropertyLength" => 5,
          "items" => { "type" => "string" },
        }, ast.children.first)
      end

      def test_additional_properties
        ast = Psych.parse("---\n  hello: world\n  foo: bar")
        assert_raises UnexpectedProperty do
          Validator.validate({
            "type" => "object",
            "properties" => {
              "hello" => { "type" => "string" },
            },
            "items" => { "type" => "string" }
          }, ast.children.first)
        end

        ast = Psych.parse("---\n  hello: world\n  foo: bar")
        assert Validator.validate({
          "type" => "object",
          "properties" => {
            "hello" => { "type" => "string" },
          },
          "items" => { "type" => "string" },
          "additionalProperties" => {
            "type" => "string"
          },
        }, ast.children.first)

        ast = Psych.parse("---\n  hello: world\n  foo: bar")
        assert_raises UnexpectedValue do
          Validator.validate({
            "type" => "object",
            "properties" => {
              "hello" => { "type" => "string" },
            },
            "items" => { "type" => "string" },
            "additionalProperties" => {
              "type" => "null"
            },
          }, ast.children.first)
        end
      end

      def test_string_min_length
        ast = Psych.parse("--- hello")
        assert_raises InvalidString do
          Validator.validate({
            "type" => "string",
            "minLength" => 6,
          }, ast.children.first)
        end

        ast = Psych.parse("--- hello")
        assert Validator.validate({
          "type" => "string",
          "minLength" => 5,
        }, ast.children.first)
      end

      def test_string_max_length
        ast = Psych.parse("--- hello")
        assert_raises InvalidString do
          Validator.validate({
            "type" => "string",
            "maxLength" => 4,
          }, ast.children.first)
        end

        ast = Psych.parse("--- hello")
        assert Validator.validate({
          "type" => "string",
          "maxLength" => 5,
        }, ast.children.first)
      end

      def test_minItems
        ast = Psych.parse("---\n- bar")
        assert_raises UnexpectedValue do
          Validator.validate({
            "type" => "array",
            "items" => { "type" => "string" },
            "minItems" => 2
          }, ast.children.first)
        end

        ast = Psych.parse("---\n- bar")
        assert Validator.validate({
          "type" => "array",
          "items" => { "type" => "string" },
          "minItems" => 1
        }, ast.children.first)
      end

      def test_regular_expression
        ast = Psych.parse("bar")
        assert_raises InvalidPattern do
          Validator.validate({
            "type" => "string",
            "pattern" => /foo/
          }, ast.children.first)
        end

        assert Validator.validate({
          "type" => "string",
          "pattern" => /bar/
        }, ast.children.first)
      end

      def test_missing_required
        ast = Psych.parse("foo: bar")
        assert_raises MissingRequiredField do
          Validator.validate({
            "type" => "object",
            "properties" => {
              "foo" => { "type" => "string" },
              "bar" => { "type" => "string" },
              "baz" => { "type" => "string" },
            },
            "required" => [ "foo", "baz"],
          }, ast.children.first)
        end

        ast = Psych.parse("---\n  foo: bar\n  baz: hello")
        assert Validator.validate({
          "type" => "object",
          "properties" => {
            "foo" => { "type" => "string" },
            "bar" => { "type" => "string" },
            "baz" => { "type" => "string" },
          },
          "required" => [ "foo", "baz"],
        }, ast.children.first)
      end

      def test_missing_tag
        ast = Psych.parse("foo: bar")
        assert_raises UnexpectedTag do
          Validator.validate({
            "type" => "object",
            "tag" => "aaron",
            "properties" => {
              "foo" => { "type" => "string" }
            }
          }, ast.children.first)
        end
      end

      def test_wrong_tag
        ast = Psych.parse("--- !lolol\nfoo: bar")
        ex = assert_raises UnexpectedTag do
          Validator.validate({
            "type" => "object",
            "tag" => "aaron",
            "properties" => {
              "foo" => { "type" => "string" }
            }
          }, ast.children.first)
        end
        assert_match(/lolol/, ex.message)
      end

      def test_wrong_type
        ast = Psych.parse("foo: bar")
        ex = assert_raises UnexpectedType do
          Validator.validate({
            "type" => "string",
          }, ast.children.first)
        end
        assert_match(/Scalar/, ex.message)

        ast = Psych.parse("foo")
        ex = assert_raises UnexpectedType do
          Validator.validate({
            "type" => "object",
            "properties" => {
              "foo" => { "type" => "string" }
            }
          }, ast.children.first)
        end
        assert_match(/Mapping/, ex.message)

        ast = Psych.parse("foo")
        ex = assert_raises UnexpectedType do
          Validator.validate({
            "type" => "array",
            "items" => { "type" => "string" }
          }, ast.children.first)
        end
        assert_match(/Sequence/, ex.message)
      end

      def test_null_error
        ast = Psych.parse("foo")
        ex = assert_raises UnexpectedValue do
          Validator.validate({
            "type" => "null",
          }, ast.children.first)
        end
        assert_match(/empty string/, ex.message)

        ast = Psych.parse("foo: bar")
        ex = assert_raises UnexpectedType do
          Validator.validate({
            "type" => "null",
          }, ast.children.first)
        end
        assert_match(/Scalar/, ex.message)
      end

      def test_boolean_error
        ast = Psych.parse("foo")
        ex = assert_raises UnexpectedValue do
          Validator.validate({
            "type" => "boolean",
          }, ast.children.first)
        end
        assert_match(/true/, ex.message)

        ast = Psych.parse("foo: bar")
        ex = assert_raises UnexpectedType do
          Validator.validate({
            "type" => "boolean",
          }, ast.children.first)
        end
        assert_match(/Scalar/, ex.message)
      end

      def test_integer_error
        ast = Psych.parse("foo")
        ex = assert_raises UnexpectedValue do
          Validator.validate({
            "type" => "integer",
          }, ast.children.first)
        end
        assert_match(/expected integer/, ex.message)

        ast = Psych.parse("'foo'")
        ex = assert_raises UnexpectedValue do
          Validator.validate({
            "type" => "integer",
          }, ast.children.first)
        end
        assert_match(/expected integer/, ex.message)

        ast = Psych.parse("foo: bar")
        ex = assert_raises UnexpectedType do
          Validator.validate({
            "type" => "integer",
          }, ast.children.first)
        end
        assert_match(/Scalar/, ex.message)
      end

      def test_error_in_array_sequence
        ast = Psych.parse("- foo\n- 1")
        assert_raises UnexpectedValue do
          Validator.validate({
            "type" => "array",
            "items" => { "type" => "integer" }
          }, ast.children.first)
        end

        ast = Psych.parse("- 1\n- foo")
        assert_raises UnexpectedValue do
          Validator.validate({
            "type" => "array",
            "items" => { "type" => "integer" }
          }, ast.children.first)
        end
      end

      def test_error_in_array_sequence_prefixItems
        ast = Psych.parse("- foo\n- 1")
        assert_raises UnexpectedValue do
          Validator.validate({
            "type" => "array",
            "prefixItems" => [
              { "type" => "integer" },
              { "type" => "integer" },
            ]
          }, ast.children.first)
        end

        ast = Psych.parse("- foo\n- 1")
        assert_raises UnexpectedValue do
          Validator.validate({
            "type" => "array",
            "prefixItems" => [
              { "type" => "string" },
              { "type" => "string" },
            ]
          }, ast.children.first)
        end
      end

      def test_extra_prefix_items_are_allowed
        ast = Psych.parse("- foo\n- 1\n- extra")
        assert Validator.validate({
          "type" => "array",
          "prefixItems" => [
            { "type" => "string" },
            { "type" => "integer" },
          ]
        }, ast.children.first)
      end

      def test_invalid_string
        ast = Psych.parse("1")
        assert_raises UnexpectedValue do
          Validator.validate({
            "type" => "string",
          }, ast.children.first)
        end

        ast = Psych.parse("false")
        assert_raises UnexpectedValue do
          Validator.validate({
            "type" => "string",
          }, ast.children.first)
        end

        ast = Psych.parse("true")
        assert_raises UnexpectedValue do
          Validator.validate({
            "type" => "string",
          }, ast.children.first)
        end

        ast = Psych.parse("--- ")
        assert_raises UnexpectedValue do
          Validator.validate({
            "type" => "string",
          }, ast.children.first)
        end
      end

      def test_valid_quoted_string
        ast = Psych.parse("'1'")
        assert Validator.validate({
          "type" => "string",
        }, ast.children.first)

        ast = Psych.parse("'false'")
        assert Validator.validate({
          "type" => "string",
        }, ast.children.first)

        ast = Psych.parse("'true'")
        assert Validator.validate({
          "type" => "string",
        }, ast.children.first)

        ast = Psych.parse("--- ''")
        assert Validator.validate({
          "type" => "string",
        }, ast.children.first)
      end

      def test_multiple_valid
        ast = Psych.parse("'1'")
        assert Validator.validate({
          "type" => ["string", "integer"],
        }, ast.children.first)
      end

      def test_multiple_invalid
        ast = Psych.parse("'1'")
        assert_raises UnexpectedValue do
          Validator.validate({
            "type" => ["null", "integer"],
          }, ast.children.first)
        end
      end

      def test_multiple_valid_array_type
        ast = Psych.parse("- '1'")
        assert Validator.validate({
          "type" => ["null", "array"],
          "items" => { "type" => "string" }
        }, ast.children.first)
      end

      def test_multiple_invalid_array_type
        ast = Psych.parse("- '1'")
        assert_raises UnexpectedValue do
          Validator.validate({
            "type" => ["null", "array"],
            "items" => { "type" => "integer" }
          }, ast.children.first)
        end

        ast = Psych.parse("- 1\n- '123'")
        assert_raises UnexpectedValue do
          Validator.validate({
            "type" => ["null", "array"],
            "items" => { "type" => "integer" }
          }, ast.children.first)
        end
      end

      def test_array_mixed_types
        ast = Psych.parse(<<-eoyml)
---
segments: 
- 3
- 0
- 0
- beta3
        eoyml
        assert Validator.validate({
          "type" => "object",
          "properties" => {
            "segments" => {
              "type" => "array",
              "items" => { "type" => ["integer", "string"] },
            }
          }
        }, ast.children.first)
      end

      def test_nullable_with_tag
        schema = {
          "type" => ["null", "object"],
          "tag" => "!foo",
          "properties" => {
            "segments" => { "type" => "string" }
          }
        }

        ast = Psych.parse(<<-eoyml)
--- !foo
segments: foo
        eoyml

        assert Validator.validate(schema, ast.children.first)

        ast = Psych.parse("---")

        assert Validator.validate(schema, ast.children.first)
      end

      def test_array_max_items
        ast = Psych.parse("- 0\n- 1")
        assert Validator.validate({
          "type" => "array",
          "items" => { "type" => "integer" },
          "maxItems" => 2,
        }, ast.children.first)

        ast = Psych.parse("- 0\n- 1")
        assert_raises UnexpectedValue do
          Validator.validate({
            "type" => "array",
            "items" => { "type" => "integer" },
            "maxItems" => 1,
          }, ast.children.first)
        end
      end

      def test_unexpected_tag
        ast = Psych.parse("--- !lolol\n foo")
        ex = assert_raises UnexpectedTag do
          Validator.validate({
            "type" => "string",
          }, ast.children.first)
        end
        assert_match(/lolol/, ex.message)
      end

      def test_object_without_specified_properties
        ast = Psych.parse("---\nfoo: bar")
        assert_raises InvalidSchema do
          Validator.validate({
            "type" => "object",
          }, ast.children.first)
        end
      end

      def test_invalid_sub_property
        ast = Psych.parse("---\nfoo: \n  hello: world")
        assert_raises UnexpectedValue do
          Validator.validate({
            "type" => "object",
            "properties" => {
              "foo" => {
                "type" => "object",
                "properties" => {
                  "hello" => {"type" => "integer"}
                }
              }
            }
          }, ast.children.first)
        end
      end

      def test_invalid_object_key_type # integer keys aren't allowed
        ast = Psych.parse("---\nfoo: \n  1: 2")
        ex = assert_raises UnexpectedValue do
          Validator.validate({
            "type" => "object",
            "properties" => {
              "foo" => {
                "type" => "object",
                "properties" => {
                  "hello" => {"type" => "integer"}
                }
              }
            }
          }, ast.children.first)
        end
        assert_match(/expected string, got integer/, ex.message)
      end

      def test_allow_objects_with_aliases
        ast = Psych.parse(<<-eoyml)
---
foo: &1
- foo
bar: *1
        eoyml
        assert Validator.validate({
          "type" => "object",
          "properties" => {
            "foo" => { "type" => "array", "items" => { "type" => "string" } },
            "bar" => { "type" => "array", "items" => { "type" => "string" } },
          },
        }, ast.children.first)
      end

      def test_optionally_disallow_aliases
        ast = Psych.parse(<<-eoyml)
---
foo: &1
- foo
bar: *1
        eoyml
        assert_raises UnexpectedAlias do
          Validator.validate({
            "type" => "object",
            "properties" => {
              "foo" => { "type" => "array", "items" => { "type" => "string" } },
              "bar" => { "type" => "array", "items" => { "type" => "string" } },
            },
          }, ast.children.first, aliases: false)
        end
      end

      class CustomInfo
        def read_tag(node)
          if node.tag == "!aaron"
            "test"
          else
            node.tag
          end
        end
      end

      def test_custom_node_info
        validator = Validator.new(CustomInfo.new)
        ast = Psych.parse("--- !aaron\nfoo: bar")
        validator.validate({
          "type" => "object",
          "tag" => "test",
          "properties" => {
            "foo" => { "type" => "string" }
          }
        }, ast.children.first)
      end
    end

    class SchemaValidationTest < Minitest::Test
      def test_missing_type
        assert_raises InvalidSchema do
          Validator.validate({}, Psych.parse("foo").children.first)
        end
      end

      def test_invalid_type_value
        assert_raises InvalidSchema do
          Validator.validate({ "type" => 42 }, Psych.parse("foo").children.first)
        end
      end

      def test_unknown_type
        assert_raises InvalidSchema do
          Validator.validate({ "type" => "map" }, Psych.parse("foo").children.first)
        end
      end

      def test_object_without_properties_or_items
        assert_raises InvalidSchema do
          Validator.validate({
            "type" => "object",
          }, Psych.parse("foo: bar").children.first)
        end
      end

      def test_array_without_items_or_prefix
        assert_raises InvalidSchema do
          Validator.validate({
            "type" => "array",
          }, Psych.parse("- foo").children.first)
        end
      end

      def test_invalid_required_type
        assert_raises InvalidSchema do
          Validator.validate({
            "type" => "object",
            "properties" => { "foo" => { "type" => "string" } },
            "required" => "foo",
          }, Psych.parse("foo: bar").children.first)
        end
      end

      def test_invalid_min_length_type
        assert_raises InvalidSchema do
          Validator.validate({
            "type" => "string",
            "minLength" => "5",
          }, Psych.parse("foo").children.first)
        end
      end

      def test_invalid_max_items_type
        assert_raises InvalidSchema do
          Validator.validate({
            "type" => "array",
            "items" => { "type" => "string" },
            "maxItems" => "2",
          }, Psych.parse("- foo").children.first)
        end
      end

      def test_invalid_pattern_type
        assert_raises InvalidSchema do
          Validator.validate({
            "type" => "string",
            "pattern" => "foo",
          }, Psych.parse("foo").children.first)
        end
      end

      def test_invalid_tag_type
        assert_raises InvalidSchema do
          Validator.validate({
            "type" => "object",
            "tag" => 42,
            "properties" => { "foo" => { "type" => "string" } },
          }, Psych.parse("foo: bar").children.first)
        end
      end

      def test_invalid_nested_schema
        assert_raises InvalidSchema do
          Validator.validate({
            "type" => "object",
            "properties" => {
              "foo" => { "type" => "bogus" }
            }
          }, Psych.parse("foo: bar").children.first)
        end
      end

      def test_invalid_prefix_items_type
        assert_raises InvalidSchema do
          Validator.validate({
            "type" => "array",
            "prefixItems" => { "type" => "string" },
          }, Psych.parse("- foo").children.first)
        end
      end

      def test_invalid_additional_properties_type
        assert_raises InvalidSchema do
          Validator.validate({
            "type" => "object",
            "properties" => { "foo" => { "type" => "string" } },
            "additionalProperties" => "string",
          }, Psych.parse("foo: bar").children.first)
        end
      end

      def test_valid_union_types
        ast = Psych.parse("foo")
        assert Validator.validate({
          "type" => ["null", "string"],
        }, ast.children.first)
      end

      def test_invalid_union_type_entry
        assert_raises InvalidSchema do
          Validator.validate({
            "type" => ["string", "bogus"],
          }, Psych.parse("foo").children.first)
        end
      end
    end

    class SymbolKeyTest < Minitest::Test
      PERSON = {
        "type" => "object",
        "properties" => {
          name: { "type" => "string" },
          "label" => { "type" => "string" },
          :"two words" => { "type" => "integer" },
        },
        "required" => [:name],
      }.freeze

      def node yaml
        Psych.parse(yaml).children.first
      end

      def test_symbol_properties_match_symbol_keys
        yaml = Psych.dump({ name: "bob", "label" => "x", :"two words" => 1 })
        assert Validator.validate(PERSON, node(yaml))
      end

      def test_symbol_property_validates_its_value
        err = assert_raises(UnexpectedValue) { Validator.validate(PERSON, node(":name: 1")) }
        assert_equal "expected string, got integer path: /:name", err.message
      end

      def test_symbol_property_does_not_match_string_key
        err = assert_raises(UnexpectedProperty) { Validator.validate(PERSON, node("name: bob")) }
        assert_equal "unknown property \"name\" path: /name", err.message
      end

      def test_string_property_does_not_match_symbol_key
        err = assert_raises(UnexpectedProperty) { Validator.validate(PERSON, node(":name: bob\n:label: x")) }
        assert_equal "unknown property \":label\" path: /:label", err.message
      end

      def test_quoted_symbol_looking_key_is_a_string
        err = assert_raises(UnexpectedProperty) { Validator.validate(PERSON, node("':name': bob")) }
        assert_equal "unknown property \":name\" path: /:name", err.message
      end

      def test_quoted_symbol_key
        assert Validator.validate(PERSON, node(":name: bob\n:\"two words\": 1"))
      end

      def test_missing_required_symbol_property
        err = assert_raises(MissingRequiredField) { Validator.validate(PERSON, node("label: x")) }
        assert_equal "missing fields :name path: /", err.message
      end

      def test_additional_symbol_keys_need_property_names_type
        schema = {
          "type" => "object",
          "properties" => { id: { "type" => "integer" } },
          "additionalProperties" => { "type" => "string" },
        }
        err = assert_raises(UnexpectedValue) { Validator.validate(schema, node(":id: 1\n:other: x")) }
        assert_equal "expected string, got symbol path: /", err.message

        schema = schema.merge("propertyNames" => { "type" => ["string", "symbol"] })
        assert Validator.validate(schema, node(":id: 1\n:other: x\nplain: y"))
      end

      def test_property_names_pattern_applies_to_symbol_keys
        schema = {
          "type" => "object",
          "properties" => { id: { "type" => "integer" } },
          "additionalProperties" => { "type" => "string" },
          "propertyNames" => { "type" => "symbol", "pattern" => /\A:[a-z]+\z/ },
        }
        assert Validator.validate(schema, node(":id: 1\n:other: x"))
        assert_raises(InvalidPattern) { Validator.validate(schema, node(":id: 1\n:Other: x")) }
      end

      def test_items_object_with_symbol_keys
        schema = { "type" => "object", "items" => { "type" => "integer" } }
        err = assert_raises(UnexpectedValue) { Validator.validate(schema, node(Psych.dump({ a: 1 }))) }
        assert_equal "expected string, got symbol path: /", err.message

        schema = schema.merge("propertyNames" => { "type" => "symbol" })
        assert Validator.validate(schema, node(Psych.dump({ a: 1, b: 2 })))
      end

      def test_property_names_type_must_be_string_or_symbol
        schema = { "type" => "object", "items" => { "type" => "integer" }, "propertyNames" => { "type" => "integer" } }
        err = assert_raises(InvalidSchema) { Validator.validate(schema, node("a: 1")) }
        assert_equal "propertyNames type must be \"string\" or \"symbol\"", err.message
      end

      def test_property_names_must_be_strings_or_symbols
        schema = { "type" => "object", "properties" => { 1 => { "type" => "integer" } } }
        err = assert_raises(InvalidSchema) { Validator::INSTANCE.validate_schema!(schema) }
        assert_equal "property name must be a String or Symbol", err.message
      end

      def test_required_entries_must_be_strings_or_symbols
        schema = { "type" => "object", "properties" => { name: { "type" => "string" } }, "required" => [1] }
        err = assert_raises(InvalidSchema) { Validator::INSTANCE.validate_schema!(schema) }
        assert_equal "\"required\" entries must be Strings or Symbols", err.message
      end
    end
  end
end
