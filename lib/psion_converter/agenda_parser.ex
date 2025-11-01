defmodule PsionConverter.AgendaParser do
  @moduledoc """
  Parser for Psion Agenda (.AGN) files.

  Agenda files are a form of Database file (DBF format) with specific
  record types for calendar entries, to-dos, anniversaries, and repeating events.

  File structure:
  - Signature: "AgendaFileType*" (null-terminated string)
  - Version information
  - Records as type/length pairs followed by data
  """

  import Bitwise
  alias PsionConverter.Parser

  @agenda_signature "AgendaFileType*"

  @doc """
  Parses an Agenda file binary.

  Returns `{:ok, entries}` with a list of parsed entries or `{:error, reason}`.
  """
  def parse(binary) when is_binary(binary) do
    with {:ok, _header, offset} <- parse_header(binary),
         {:ok, records} <- parse_records(binary, offset) do
      {:ok, records}
    end
  end

  @doc """
  Validates the Agenda file header.

  Returns `{:ok, header_info, next_offset}` or `{:error, reason}`.
  """
  def parse_header(binary) do
    with {:ok, signature, _sig_len} <- Parser.read_cstr(binary, 0) do
      if signature == @agenda_signature do
        # Read version information
        # Offset 16: version word
        {:ok, version, _} = Parser.read_u16(binary, 16)

        header = %{
          signature: signature,
          version: version,
          file_type: :agenda
        }

        # Records start after the 32-byte header
        {:ok, header, 32}
      else
        {:error, "Invalid Agenda file signature: expected '#{@agenda_signature}', got '#{signature}'"}
      end
    end
  end

  @doc """
  Parses all records from the Agenda file starting at the given offset.

  Returns `{:ok, records}` or `{:error, reason}`.
  """
  def parse_records(binary, start_offset) do
    parse_records_loop(binary, start_offset, [])
  end

  defp parse_records_loop(binary, offset, acc) do
    # Check if we've reached the end of the file
    if offset >= byte_size(binary) do
      {:ok, Enum.reverse(acc)}
    else
      case parse_single_record(binary, offset) do
        {:ok, record, next_offset} ->
          parse_records_loop(binary, next_offset, [record | acc])

        {:error, :end_of_file} ->
          {:ok, Enum.reverse(acc)}

        {:error, reason} ->
          {:error, reason}
      end
    end
  end

  @doc """
  Parses a single record (type/length pair followed by data).

  Returns `{:ok, record, next_offset}` or `{:error, reason}`.
  """
  def parse_single_record(binary, offset) do
    # Check if we have enough bytes for type/length
    if offset + 2 > byte_size(binary) do
      {:error, :end_of_file}
    else
      with {:ok, type_length, _} <- Parser.read_u16(binary, offset) do
        # Extract type (high 4 bits) and length (low 12 bits)
        type = type_length >>> 12
        length = type_length &&& 0x0FFF

        # Validate we have enough data
        data_start = offset + 2
        data_end = data_start + length

        if data_end > byte_size(binary) do
          {:error, :truncated_record}
        else
          {:ok, data} = Parser.read_bytes(binary, data_start, length)

          record = %{
            type: type,
            length: length,
            offset: offset,
            data: data
          }

          {:ok, record, data_end}
        end
      end
    end
  end

  @doc """
  Groups and organizes records by type.

  Returns a map with records organized by their type.
  """
  def organize_records(records) do
    records
    |> Enum.group_by(& &1.type)
    |> Map.new()
  end

  @doc """
  Filters out deleted records (type 0).

  Returns a list of active records.
  """
  def filter_active_records(records) do
    Enum.reject(records, fn record -> record.type == 0 end)
  end

  @doc """
  Extracts entry records (types 1-4).

  Returns a list of entry records.
  """
  def extract_entries(records) do
    Enum.filter(records, fn record -> record.type in 1..4 end)
  end

  @doc """
  Extracts repeat records (type 5).

  Returns a list of repeat records.
  """
  def extract_repeats(records) do
    Enum.filter(records, fn record -> record.type == 5 end)
  end

  @doc """
  Extracts to-do list definition records (type 9).

  Returns a list of to-do list records.
  """
  def extract_todo_lists(records) do
    Enum.filter(records, fn record -> record.type == 9 end)
  end

  @doc """
  Extracts descriptive records (types 10-14).

  Returns a list of descriptive records.
  """
  def extract_descriptive_records(records) do
    Enum.filter(records, fn record -> record.type in 10..14 end)
  end
end
