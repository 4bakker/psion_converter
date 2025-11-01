defmodule PsionConverter.SpreadsheetFormatter do
  @moduledoc """
  Formats parsed spreadsheet cells into human-readable text.

  Converts a list of cells into a grid-style text representation with
  column headers (A, B, C, etc.) and row numbers.
  """

  @doc """
  Formats a list of cells into a text table.

  Returns a string representation of the spreadsheet.

  ## Examples

      cells = [
        %{row: 0, col: 0, value: "Name"},
        %{row: 0, col: 1, value: "Age"},
        %{row: 1, col: 0, value: "John"},
        %{row: 1, col: 1, value: 25}
      ]

      text = SpreadsheetFormatter.format_cells(cells)
  """
  def format_cells(cells) when is_list(cells) do
    if Enum.empty?(cells) do
      "(Empty spreadsheet)"
    else
      grid = build_grid(cells)
      format_grid(grid)
    end
  end

  @doc """
  Builds a sparse grid structure from a list of cells.

  Returns a map containing:
  - `:data` - map of {row, col} => value
  - `:min_row` - minimum row index
  - `:max_row` - maximum row index
  - `:min_col` - minimum column index
  - `:max_col` - maximum column index
  """
  def build_grid(cells) do
    data =
      cells
      |> Enum.reject(fn cell -> cell.value == nil end)
      |> Enum.map(fn cell -> {{cell.row, cell.col}, cell.value} end)
      |> Enum.into(%{})

    if Enum.empty?(data) do
      %{data: %{}, min_row: 0, max_row: 0, min_col: 0, max_col: 0}
    else
      rows = Enum.map(cells, & &1.row)
      cols = Enum.map(cells, & &1.col)

      %{
        data: data,
        min_row: Enum.min(rows),
        max_row: Enum.max(rows),
        min_col: Enum.min(cols),
        max_col: Enum.max(cols)
      }
    end
  end

  @doc """
  Formats a grid structure into a text table.
  """
  def format_grid(grid) do
    if Enum.empty?(grid.data) do
      "(Empty spreadsheet)"
    else
      # Calculate column widths
      col_widths = calculate_column_widths(grid)

      # Build header row
      header = format_header_row(grid, col_widths)

      # Build separator
      separator = format_separator(grid, col_widths)

      # Build data rows
      rows =
        for row <- grid.min_row..grid.max_row do
          format_data_row(row, grid, col_widths)
        end

      ([header, separator] ++ rows)
      |> Enum.join("\n")
    end
  end

  defp calculate_column_widths(grid) do
    for col <- grid.min_col..grid.max_col, into: %{} do
      max_width =
        for row <- grid.min_row..grid.max_row do
          case Map.get(grid.data, {row, col}) do
            nil -> 0
            value -> String.length(format_value(value))
          end
        end
        |> Enum.max()

      # Ensure minimum width for column header
      header_width = String.length(column_name(col))
      {col, max(max(max_width, header_width), 4)}
    end
  end

  defp format_header_row(grid, col_widths) do
    headers =
      for col <- grid.min_col..grid.max_col do
        width = col_widths[col]
        String.pad_trailing(column_name(col), width)
      end

    "     | " <> Enum.join(headers, " | ")
  end

  defp format_separator(grid, col_widths) do
    separators =
      for col <- grid.min_col..grid.max_col do
        String.duplicate("-", col_widths[col])
      end

    "-----+-" <> Enum.join(separators, "-+-")
  end

  defp format_data_row(row, grid, col_widths) do
    row_label = String.pad_leading(Integer.to_string(row + 1), 4)

    cells =
      for col <- grid.min_col..grid.max_col do
        width = col_widths[col]

        case Map.get(grid.data, {row, col}) do
          nil ->
            String.duplicate(" ", width)

          value ->
            formatted = format_value(value)
            align_cell_value(formatted, width, value)
        end
      end

    "#{row_label} | " <> Enum.join(cells, " | ")
  end

  defp align_cell_value(formatted, width, value) when is_number(value) do
    String.pad_leading(formatted, width)
  end

  defp align_cell_value(formatted, width, _value) do
    String.pad_trailing(formatted, width)
  end

  defp format_value(value) when is_float(value) do
    # Format floats with appropriate precision
    cond do
      value == 0.0 ->
        "0"

      abs(value) >= 1000000 or abs(value) < 0.001 ->
        # Use scientific notation for very large or very small numbers
        :io_lib.format("~.6e", [value]) |> IO.iodata_to_binary()

      true ->
        # Regular decimal notation, removing trailing zeros
        formatted = :io_lib.format("~.10f", [value]) |> IO.iodata_to_binary()
        formatted
        |> String.replace(~r/\.?0+$/, "")
        |> case do
          "" -> "0"
          result -> result
        end
    end
  end

  defp format_value(value) when is_integer(value) do
    Integer.to_string(value)
  end

  defp format_value(value) when is_binary(value) do
    value
  end

  defp format_value(value) do
    inspect(value)
  end

  @doc """
  Converts a zero-indexed column number to a column name (A, B, C, ..., Z, AA, AB, ...).
  """
  def column_name(col) when is_integer(col) and col >= 0 do
    column_name_recursive(col, [])
  end

  defp column_name_recursive(col, acc) when col < 26 do
    char = <<col + ?A>>
    List.to_string([char | acc])
  end

  defp column_name_recursive(col, acc) do
    remainder = rem(col, 26)
    quotient = div(col, 26) - 1
    char = <<remainder + ?A>>
    column_name_recursive(quotient, [char | acc])
  end
end
