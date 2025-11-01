defmodule PsionConverter.WordHeader do
  @moduledoc """
  Parser for Psion Series 3a Word file header section.

  Psion 3a Word files start with the signature "PSIONWPDATAFILE".
  """

  alias PsionConverter.Parser

  # Psion 3a signature
  @psion3a_signature "PSIONWPDATAFILE\0"

  @doc """
  Parses the header section of a Psion Series 3a Word file.

  Returns `{:ok, header_info, bytes_read}` or `{:error, reason}`.

  The header_info map contains:
  - `:file_format` - :psion3a
  - `:file_type` - :word_file
  """
  def parse(binary) when is_binary(binary) do
    case Parser.read_bytes(binary, 0, 16) do
      {:ok, @psion3a_signature} ->
        {:ok,
         %{
           file_format: :psion3a,
           file_type: :word_file
         }, 16}

      {:ok, other} ->
        {:error, "Invalid Psion 3a Word file signature: expected '#{@psion3a_signature}', got '#{inspect(other)}'"}

      {:error, reason} ->
        {:error, reason}
    end
  end
end
