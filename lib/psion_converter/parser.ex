defmodule PsionConverter.Parser do
  @moduledoc """
  Low-level binary parsing utilities for Psion file format.

  All integers are stored in little-endian format.
  """

  import Bitwise

  @doc """
  Reads an unsigned 8-bit integer from the binary at the given offset.

  Returns `{:ok, value, bytes_read}` or `{:error, reason}`.
  """
  def read_u8(binary, offset) when is_binary(binary) and is_integer(offset) do
    case binary do
      <<_::binary-size(offset), value::unsigned-integer-8, _::binary>> ->
        {:ok, value, 1}

      _ ->
        {:error, :out_of_bounds}
    end
  end

  @doc """
  Reads an unsigned 16-bit integer (little-endian) from the binary at the given offset.

  Returns `{:ok, value, bytes_read}` or `{:error, reason}`.
  """
  def read_u16(binary, offset) when is_binary(binary) and is_integer(offset) do
    case binary do
      <<_::binary-size(offset), value::unsigned-little-integer-16, _::binary>> ->
        {:ok, value, 2}

      _ ->
        {:error, :out_of_bounds}
    end
  end

  @doc """
  Reads an unsigned 32-bit integer (little-endian) from the binary at the given offset.

  Returns `{:ok, value, bytes_read}` or `{:error, reason}`.
  """
  def read_u32(binary, offset) when is_binary(binary) and is_integer(offset) do
    case binary do
      <<_::binary-size(offset), value::unsigned-little-integer-32, _::binary>> ->
        {:ok, value, 4}

      _ ->
        {:error, :out_of_bounds}
    end
  end

  @doc """
  Reads a variable-length integer in X format.

  X format encoding:
  - If lowest bit is 0: value is (byte >> 1), length is 1
  - If lowest 2 bits are 01: value is (u16 >> 2), length is 2
  - If lowest 3 bits are 011: value is (u32 >> 3), length is 4

  Returns `{:ok, value, bytes_read}` or `{:error, reason}`.
  """
  def read_variable_int(binary, offset) when is_binary(binary) and is_integer(offset) do
    with {:ok, first_byte, _} <- read_u8(binary, offset) do
      cond do
        # Single byte: lowest bit is 0
        (first_byte &&& 0x01) == 0x00 ->
          value = first_byte >>> 1
          {:ok, value, 1}

        # Two bytes: lowest 2 bits are 01
        (first_byte &&& 0x03) == 0x01 ->
          with {:ok, word, _} <- read_u16(binary, offset) do
            value = word >>> 2
            {:ok, value, 2}
          end

        # Four bytes: lowest 3 bits are 011
        (first_byte &&& 0x07) == 0x03 ->
          with {:ok, dword, _} <- read_u32(binary, offset) do
            value = dword >>> 3
            {:ok, value, 4}
          end

        true ->
          {:error, :invalid_variable_int_encoding}
      end
    end
  end

  @doc """
  Reads a UCS2/UTF-8 encoded character from the binary.

  The Psion files use UTF-8 encoding for text.

  Returns `{:ok, codepoint, bytes_read}` or `{:error, reason}`.
  """
  def read_utf8_char(binary, offset) when is_binary(binary) and is_integer(offset) do
    with {:ok, first_byte, _} <- read_u8(binary, offset) do
      cond do
        # Single byte character (ASCII)
        first_byte < 0x80 ->
          {:ok, first_byte, 1}

        # Two-byte character
        first_byte < 0xE0 ->
          with {:ok, second_byte, _} <- read_u8(binary, offset + 1) do
            if (second_byte &&& 0xC0) != 0x80 do
              {:error, :invalid_utf8_sequence}
            else
              codepoint = ((first_byte &&& 0x1F) <<< 6) ||| (second_byte &&& 0x3F)
              {:ok, codepoint, 2}
            end
          end

        # Three-byte character
        first_byte < 0xF0 ->
          with {:ok, second_byte, _} <- read_u8(binary, offset + 1),
               {:ok, third_byte, _} <- read_u8(binary, offset + 2) do
            if (second_byte &&& 0xC0) != 0x80 or (third_byte &&& 0xC0) != 0x80 do
              {:error, :invalid_utf8_sequence}
            else
              codepoint =
                ((first_byte &&& 0x0F) <<< 12) |||
                  ((second_byte &&& 0x3F) <<< 6) |||
                  (third_byte &&& 0x3F)

              {:ok, codepoint, 3}
            end
          end

        true ->
          {:error, :unsupported_utf8_character}
      end
    end
  end

  @doc """
  Reads multiple bytes from the binary starting at the given offset.

  Returns `{:ok, bytes}` or `{:error, reason}`.
  """
  def read_bytes(binary, offset, count)
      when is_binary(binary) and is_integer(offset) and is_integer(count) do
    case binary do
      <<_::binary-size(offset), bytes::binary-size(count), _::binary>> ->
        {:ok, bytes}

      _ ->
        {:error, :out_of_bounds}
    end
  end

  @doc """
  Reads a qstr (counted string) from the binary at the given offset.

  A qstr consists of a 1-byte length field followed by that many bytes.
  The string may contain zero bytes and can be 0 to 255 bytes long.

  Returns `{:ok, string, bytes_read}` or `{:error, reason}`.
  """
  def read_qstr(binary, offset) when is_binary(binary) and is_integer(offset) do
    with {:ok, length, _} <- read_u8(binary, offset),
         {:ok, bytes} <- read_bytes(binary, offset + 1, length) do
      {:ok, bytes, length + 1}
    end
  end

  @doc """
  Reads a cstr (null-terminated string) from the binary at the given offset.

  A cstr consists of non-zero bytes followed by a zero byte terminator.
  The string may have zero length (just the terminating byte).

  Returns `{:ok, string, bytes_read}` or `{:error, reason}`.
  """
  def read_cstr(binary, offset) when is_binary(binary) and is_integer(offset) do
    case binary do
      <<_::binary-size(offset), rest::binary>> ->
        find_null_terminator(rest, 0)

      _ ->
        {:error, :out_of_bounds}
    end
  end

  defp find_null_terminator(binary, pos) do
    case binary do
      <<_::binary-size(pos), 0, _::binary>> ->
        {:ok, string} = read_bytes(binary, 0, pos)
        {:ok, string, pos + 1}

      <<_::binary-size(pos), _::8, _::binary>> ->
        find_null_terminator(binary, pos + 1)

      _ ->
        {:error, :no_null_terminator}
    end
  end

  @doc """
  Reads a day number from the binary at the given offset.

  Day numbers are stored as unsigned 16-bit integers representing
  the number of days since an epoch date.
  - Series 3t: 1900-01-01
  - Series 3a/3c/Siena: 1970-01-01 (used in these files)

  Returns `{:ok, day_number, bytes_read}` or `{:error, reason}`.
  """
  def read_day_number(binary, offset) do
    read_u16(binary, offset)
  end

  @doc """
  Reads a time value from the binary at the given offset.

  Times are stored as unsigned 16-bit integers representing
  minutes past midnight (0-1439).

  Returns `{:ok, minutes, bytes_read}` or `{:error, reason}`.
  """
  def read_time_minutes(binary, offset) do
    read_u16(binary, offset)
  end

  @doc """
  Reads a signed 16-bit integer (little-endian) from the binary at the given offset.

  Returns `{:ok, value, bytes_read}` or `{:error, reason}`.
  """
  def read_i16(binary, offset) when is_binary(binary) and is_integer(offset) do
    case binary do
      <<_::binary-size(offset), value::signed-little-integer-16, _::binary>> ->
        {:ok, value, 2}

      _ ->
        {:error, :out_of_bounds}
    end
  end

  @doc """
  Reads a signed 32-bit integer (little-endian) from the binary at the given offset.

  Returns `{:ok, value, bytes_read}` or `{:error, reason}`.
  """
  def read_i32(binary, offset) when is_binary(binary) and is_integer(offset) do
    case binary do
      <<_::binary-size(offset), value::signed-little-integer-32, _::binary>> ->
        {:ok, value, 4}

      _ ->
        {:error, :out_of_bounds}
    end
  end

  @doc """
  Reads a 64-bit IEEE 754 floating-point number (little-endian) from the binary at the given offset.

  Returns `{:ok, value, bytes_read}` or `{:error, reason}`.
  """
  def read_f64(binary, offset) when is_binary(binary) and is_integer(offset) do
    case binary do
      <<_::binary-size(offset), value::float-little-64, _::binary>> ->
        {:ok, value, 8}

      _ ->
        {:error, :out_of_bounds}
    end
  end
end
