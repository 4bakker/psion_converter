defmodule PsionConverter.SpreadsheetParser do
  @moduledoc """
  Parser for Psion Spreadsheet (.SPR) files.

  Parses the binary format according to the SPR format specification,
  extracting cell data from spreadsheet files.
  """

  import Bitwise
  import PsionConverter.Parser

  @header_signature "SPREADSHEET"
  @header_size 22

  # Record types
  @record_type_formula 1
  @record_type_cell 2

  # Cell content types (bits 0-2 of flags)
  @cell_type_blank 0
  @cell_type_real_constant 1
  @cell_type_text_constant 2
  @cell_type_word_constant 3
  @cell_type_real_formula 5
  @cell_type_text_formula 6

  @doc """
  Parses a Psion Spreadsheet file binary and returns a list of cells.

  Returns `{:ok, cells}` where cells is a list of cell maps, or `{:error, reason}`.

  Each cell map contains:
  - `:row` - zero-indexed row number
  - `:col` - zero-indexed column number
  - `:value` - the cell value (number, string, or nil for blank)
  """
  def parse(binary) when is_binary(binary) do
    with {:ok, _header} <- parse_header(binary),
         {:ok, cells} <- parse_records(binary, @header_size) do
      {:ok, cells}
    end
  end

  @doc """
  Parses and validates the SPR file header.

  Returns `{:ok, header_map}` or `{:error, reason}`.
  """
  def parse_header(binary) when is_binary(binary) do
    with {:ok, signature} <- read_bytes(binary, 0, 11),
         {:ok, format_version, _} <- read_u16(binary, 16),
         {:ok, offset_value, _} <- read_u16(binary, 18),
         {:ok, runtime_version, _} <- read_u16(binary, 20) do
      if signature == @header_signature do
        header = %{
          signature: signature,
          format_version: format_version,
          offset_value: offset_value,
          runtime_version: runtime_version
        }

        {:ok, header}
      else
        {:error, :invalid_spreadsheet_signature}
      end
    end
  end

  @doc """
  Parses all records from the binary starting at the given offset.

  Returns `{:ok, cells}` where cells is a list of parsed cell data.
  """
  def parse_records(binary, offset) do
    parse_records_recursive(binary, offset, [])
  end

  defp parse_records_recursive(binary, offset, cells) do
    if offset >= byte_size(binary) do
      {:ok, Enum.reverse(cells)}
    else
      case read_u16(binary, offset) do
        {:ok, record_type, _} ->
          case read_u16(binary, offset + 2) do
            {:ok, data_size, _} ->
              record_start = offset + 4
              record_end = record_start + data_size

              if record_end > byte_size(binary) do
                {:ok, Enum.reverse(cells)}
              else
                case parse_record(record_type, binary, record_start, data_size) do
                  {:ok, nil} ->
                    parse_records_recursive(binary, record_end, cells)

                  {:ok, cell} ->
                    parse_records_recursive(binary, record_end, [cell | cells])

                  {:error, _reason} ->
                    # Skip malformed records and continue
                    parse_records_recursive(binary, record_end, cells)
                end
              end

            {:error, _} ->
              {:ok, Enum.reverse(cells)}
          end

        {:error, _} ->
          {:ok, Enum.reverse(cells)}
      end
    end
  end

  defp parse_record(@record_type_cell, binary, offset, _size) do
    parse_cell_record(binary, offset)
  end

  defp parse_record(_other_type, _binary, _offset, _size) do
    # Skip non-cell records (formulas, column widths, etc.)
    {:ok, nil}
  end

  @doc """
  Parses a cell record (type 2) from the binary.

  Returns `{:ok, cell_map}` or `{:error, reason}`.
  """
  def parse_cell_record(binary, offset) do
    with {:ok, col, _} <- read_u16(binary, offset),
         {:ok, row, _} <- read_u16(binary, offset + 2),
         {:ok, flags, _} <- read_u8(binary, offset + 4) do
      # Cell references in cell records should be 0-0x1FFF (0-8191)
      # Values 0x8000-0x9FFF and 0xE000-0xFFFF are relative references only valid in formulas
      max_valid_coord = 0x1FFF

      if row > max_valid_coord or col > max_valid_coord do
        # Invalid cell reference - likely corrupt data or wrong format
        {:error, :invalid_cell_reference}
      else
        cell_type = flags &&& 0x07

        case parse_cell_value(cell_type, binary, offset + 6) do
          {:ok, value} ->
            cell = %{
              row: row,
              col: col,
              value: value
            }

            {:ok, cell}

          {:error, reason} ->
            {:error, reason}
        end
      end
    end
  end

  defp parse_cell_value(@cell_type_blank, _binary, _offset) do
    {:ok, nil}
  end

  defp parse_cell_value(@cell_type_real_constant, binary, offset) do
    case read_f64(binary, offset) do
      {:ok, value, _} -> {:ok, value}
      error -> error
    end
  end

  defp parse_cell_value(@cell_type_text_constant, binary, offset) do
    case read_qstr(binary, offset) do
      {:ok, text, _} -> {:ok, text}
      error -> error
    end
  end

  defp parse_cell_value(@cell_type_word_constant, binary, offset) do
    case read_u16(binary, offset) do
      {:ok, value, _} -> {:ok, value}
      error -> error
    end
  end

  defp parse_cell_value(@cell_type_real_formula, binary, offset) do
    # Skip formula index (2 bytes) and read the calculated value
    case read_f64(binary, offset + 2) do
      {:ok, value, _} -> {:ok, value}
      error -> error
    end
  end

  defp parse_cell_value(@cell_type_text_formula, binary, offset) do
    # Skip formula index (2 bytes) and read the calculated value
    case read_qstr(binary, offset + 2) do
      {:ok, text, _} -> {:ok, text}
      error -> error
    end
  end

  defp parse_cell_value(_unknown_type, _binary, _offset) do
    {:ok, nil}
  end
end
