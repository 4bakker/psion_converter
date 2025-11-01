defmodule PsionConverter.WordPsion3aParser do
  @moduledoc """
  Parser for Psion 3a Word files based on official format specification.

  File structure (from https://www.davros.org/psion/psionics/word.fmt):
  1. Header: "PSIONWPDATAFILE" (16 bytes)
  2. Format version (word): 1 for unencrypted
  3. Encryption info and padding to offset 38
  4. Records with structure:
     - Offset 0 (word): record type (1-9)
     - Offset 2 (word): size of data portion
     - Offset 4+: data

  Record type 8 contains the actual text with special bytes:
  - 0x00 = paragraph separator
  - 0x07 = unbreakable hyphen
  - 0x0E = soft hyphen (shown only at line break)
  - 0x0F = unbreakable space
  """


  @doc """
  Extracts text from a Psion 3a Word file.

  Returns `{:ok, paragraphs}` or `{:error, reason}`.
  """
  def extract_text(binary) when is_binary(binary) do
    # Skip header and version info (36 bytes = offset where records start)
    # Offset 0-15: "PSIONWPDATAFILE\0"
    # Offset 16-35: version, encryption info, padding
    # Offset 36+: Records
    <<_header::binary-size(36), records::binary>> = binary

    # Parse records to find type 8 (actual text)
    case find_text_record(records) do
      {:ok, text_data} ->
        paragraphs = parse_text_data(text_data)
        {:ok, paragraphs}

      :not_found ->
        {:error, "Text record (type 8) not found"}
    end
  end

  # Find record type 8 (actual text record)
  defp find_text_record(binary), do: find_text_record(binary, 0)

  defp find_text_record(<<>>, _offset), do: :not_found

  defp find_text_record(binary, offset) when byte_size(binary) >= 4 do
    # Read record type (word = 2 bytes, little-endian)
    <<record_type::unsigned-little-integer-16, data_size::unsigned-little-integer-16,
      rest::binary>> = binary

    if record_type == 8 do
      # Found text record! Extract the data portion
      <<text_data::binary-size(data_size), _::binary>> = rest
      {:ok, text_data}
    else
      # Skip this record and continue
      skip_size = data_size

      if byte_size(rest) >= skip_size do
        <<_skipped::binary-size(skip_size), next_records::binary>> = rest
        find_text_record(next_records, offset + 4 + skip_size)
      else
        :not_found
      end
    end
  end

  defp find_text_record(_, _), do: :not_found

  # Parse the text data from record type 8
  # Byte 0x00 is paragraph separator
  defp parse_text_data(text_data) do
    text_data
    |> :binary.bin_to_list()
    |> split_paragraphs([])
    |> Enum.map(&process_paragraph/1)
    |> Enum.filter(&(&1 != ""))
    |> Enum.reverse()
  end

  # Split text by paragraph separator (0x00)
  defp split_paragraphs([], acc), do: acc

  defp split_paragraphs(bytes, acc) do
    case Enum.split_while(bytes, &(&1 != 0x00)) do
      {para_bytes, []} ->
        # Last paragraph (no separator)
        [para_bytes | acc]

      {para_bytes, [0x00 | rest]} ->
        # Found separator, continue with rest
        split_paragraphs(rest, [para_bytes | acc])
    end
  end

  # Process a paragraph: convert bytes to text, handling special characters
  defp process_paragraph(bytes) do
    bytes
    |> Enum.map(&convert_byte/1)
    |> IO.iodata_to_binary()
    |> String.trim()
  end

  # Convert special bytes according to Psion spec
  defp convert_byte(0x07), do: "-"  # unbreakable hyphen
  defp convert_byte(0x0E), do: ""   # soft hyphen (only shown at line break, skip it)
  defp convert_byte(0x0F), do: " "  # unbreakable space

  # Printable ASCII
  defp convert_byte(byte) when byte >= 0x20 and byte <= 0x7E, do: <<byte>>

  # Tab, newline, carriage return - convert to space
  defp convert_byte(byte) when byte in [0x09, 0x0A, 0x0D], do: " "

  # Skip all other control characters
  defp convert_byte(_), do: ""
end
