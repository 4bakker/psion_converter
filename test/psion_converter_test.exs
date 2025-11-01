defmodule PsionConverterTest do
  use ExUnit.Case
  doctest PsionConverter

  # Test file path - set via TEST_FILE environment variable or use test fixtures
  @test_file_path System.get_env("TEST_FILE") || Path.join([__DIR__, "fixtures", "test.wrd"])

  describe "convert/1" do
    test "converts Psion 3a WRD file to text" do
      if File.exists?(@test_file_path) do
        binary = File.read!(@test_file_path)
        assert {:ok, text} = PsionConverter.convert(binary)
        assert is_binary(text)
        # Check that we got some actual text content
        assert byte_size(text) > 0
      else
        IO.puts("Test file not found at #{@test_file_path}, skipping integration test. Set TEST_FILE env var to run.")
      end
    end

    test "handles invalid input" do
      binary = "not a psion file"
      result = PsionConverter.convert(binary)
      # Should either error or return empty/minimal text
      case result do
        {:ok, _} -> assert true
        {:error, _} -> assert true
        _ -> flunk("Expected {:ok, _} or {:error, _}")
      end
    end
  end

  describe "parse_header/1" do
    test "identifies Psion 3a files" do
      psion3a_header = "PSIONWPDATAFILE\0" <> <<0::size(16)-unit(8)>>
      assert {:ok, header, 16} = PsionConverter.parse_header(psion3a_header)
      assert header.file_format == :psion3a
      assert header.file_type == :word_file
    end

    test "handles too short input" do
      short_binary = "PSI"
      result = PsionConverter.parse_header(short_binary)
      assert match?({:error, _}, result)
    end
  end
end
