defmodule PsionConverter do
  @moduledoc """
  Psion file converter supporting Word (.WRD), Agenda (.AGN), and Spreadsheet (.SPR) files.

  This module provides the main conversion functionality to extract plain text
  from Psion Word files, human-readable entries from Agenda files, and
  formatted tables from Spreadsheet files.

  ## Usage

      # Convert Word file
      binary = File.read!("document.WRD")
      {:ok, text} = PsionConverter.convert(binary)
      IO.puts(text)

      # Convert Agenda file
      binary = File.read!("agenda.AGN")
      {:ok, text} = PsionConverter.convert_agenda(binary)
      IO.puts(text)

      # Convert Spreadsheet file
      binary = File.read!("spreadsheet.SPR")
      {:ok, text} = PsionConverter.convert_spreadsheet(binary)
      IO.puts(text)

  """

  # Word file modules
  alias PsionConverter.{WordHeader, WordTextSection, WordPsion3aParser}
  # Agenda file modules
  alias PsionConverter.{AgendaParser, AgendaRecord, AgendaFormatter}
  # Spreadsheet file modules
  alias PsionConverter.{SpreadsheetParser, SpreadsheetFormatter}

  @doc """
  Converts a Psion Word file binary to plain text.

  Returns `{:ok, text}` on success or `{:error, reason}` on failure.

  ## Examples

      binary = File.read!("document.WRD")
      {:ok, text} = PsionConverter.convert(binary)
      IO.puts(text)

  """
  def convert(binary) when is_binary(binary) do
    case parse_header(binary) do
      {:ok, %{file_format: :psion3a}, _} ->
        convert_psion3a(binary)

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp convert_psion3a(binary) do
    with {:ok, paragraphs} <- WordPsion3aParser.extract_text(binary) do
      text = WordTextSection.paragraphs_to_text(paragraphs)
      {:ok, text}
    end
  end

  @doc """
  Parses and validates the file header.

  Returns `{:ok, header, bytes_read}` or `{:error, reason}`.
  """
  def parse_header(binary) do
    case WordHeader.parse(binary) do
      {:ok, header, bytes_read} ->
        {:ok, header, bytes_read}

      {:error, reason} ->
        {:error, "Header parsing failed: #{reason}"}
    end
  end


  @doc """
  Converts a Psion Agenda file binary to human-readable text.

  Returns `{:ok, text}` on success or `{:error, reason}` on failure.

  ## Examples

      binary = File.read!("agenda.AGN")
      {:ok, text} = PsionConverter.convert_agenda(binary)
      IO.puts(text)

  """
  def convert_agenda(binary) when is_binary(binary) do
    with {:ok, records} <- AgendaParser.parse(binary),
         parsed_records <- parse_agenda_records(records) do
      text = AgendaFormatter.format_records(parsed_records)
      {:ok, text}
    end
  end

  defp parse_agenda_records(records) do
    records
    |> Enum.map(fn record ->
      case AgendaRecord.parse_record(record) do
        {:ok, parsed} -> parsed
        {:error, _} -> record
      end
    end)
  end

  @doc """
  Converts a Psion Spreadsheet file binary to formatted text.

  Returns `{:ok, text}` on success or `{:error, reason}` on failure.

  ## Examples

      binary = File.read!("spreadsheet.SPR")
      {:ok, text} = PsionConverter.convert_spreadsheet(binary)
      IO.puts(text)

  """
  def convert_spreadsheet(binary) when is_binary(binary) do
    with {:ok, cells} <- SpreadsheetParser.parse(binary) do
      text = SpreadsheetFormatter.format_cells(cells)
      {:ok, text}
    end
  end

  @doc """
  Extracts file information without full conversion.

  Returns `{:ok, info_map}` with header information.
  """
  def file_info(binary) when is_binary(binary) do
    case WordHeader.parse(binary) do
      {:ok, header, _} ->
        info = %{
          file_type: header.file_type,
          file_format: header.file_format
        }
        {:ok, info}

      {:error, reason} ->
        {:error, reason}
    end
  end
end
