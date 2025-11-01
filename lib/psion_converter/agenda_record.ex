defmodule PsionConverter.AgendaRecord do
  @moduledoc """
  Parser for individual Agenda record types.

  Handles parsing of:
  - Type 1: Timed day entries
  - Type 2: Untimed day entries
  - Type 3: Anniversary entries
  - Type 4: To-do entries
  - Type 5: Repeat information
  - Type 9: To-do list definitions
  - Types 10-14: Descriptive records
  """

  import Bitwise
  alias PsionConverter.Parser

  @doc """
  Parses a record based on its type.

  Returns `{:ok, parsed_record}` or `{:error, reason}`.
  """
  def parse_record(%{type: type, data: data} = record) do
    case type do
      1 -> parse_timed_entry(data, record)
      2 -> parse_untimed_entry(data, record)
      3 -> parse_anniversary(data, record)
      4 -> parse_todo_entry(data, record)
      5 -> parse_repeat_info(data, record)
      6 -> parse_anonymous_data(data, record)
      8 -> parse_entry_code_descriptive(data, record)
      9 -> parse_todo_list(data, record)
      type when type in 10..14 -> parse_descriptive_record(data, record)
      15 -> {:ok, Map.put(record, :parsed, %{type: :incomplete})}
      0 -> {:ok, Map.put(record, :parsed, %{type: :deleted})}
      _ -> {:ok, Map.put(record, :parsed, %{type: :unknown})}
    end
  end

  @doc """
  Parses a type 1 record (timed day entry).

  Format:
  - Offset 0 (word): day number
  - Offset 2 (word): time in minutes past midnight
  - Offset 4 (byte): attributes
  - Offset 5 (byte): entry code
  - Offset 6 (word): length in minutes
  - Offset 8 (byte): text style
  - Offset 9 (qstr): text
  - Optional: alarm part
  - Optional: memo part
  """
  def parse_timed_entry(data, record) when is_binary(data) do
    with {:ok, day_number, _} <- Parser.read_u16(data, 0),
         {:ok, time_minutes, _} <- Parser.read_u16(data, 2),
         {:ok, attributes, _} <- Parser.read_u8(data, 4),
         {:ok, entry_code, _} <- Parser.read_u8(data, 5),
         {:ok, duration_minutes, _} <- Parser.read_u16(data, 6),
         {:ok, text_style, _} <- Parser.read_u8(data, 8),
         {:ok, text, text_len} <- Parser.read_qstr(data, 9) do

      attrs = parse_attributes(attributes)
      offset_after_text = 9 + text_len

      # Parse optional alarm
      {alarm, offset_after_alarm} =
        if attrs.has_alarm do
          case parse_alarm(data, offset_after_text) do
            {:ok, alarm_data, alarm_len} ->
              {alarm_data, offset_after_text + alarm_len}
            _ ->
              {nil, offset_after_text}
          end
        else
          {nil, offset_after_text}
        end

      # Parse optional memo
      memo =
        if attrs.has_memo do
          case parse_memo(data, offset_after_alarm) do
            {:ok, memo_data, _memo_len} -> memo_data
            _ -> nil
          end
        else
          nil
        end

      parsed = %{
        type: :timed_entry,
        day_number: day_number,
        time_minutes: time_minutes,
        duration_minutes: duration_minutes,
        entry_code: entry_code,
        text: text,
        text_style: parse_text_style(text_style),
        attributes: attrs,
        alarm: alarm,
        memo: memo
      }

      {:ok, Map.put(record, :parsed, parsed)}
    end
  end

  @doc """
  Parses a type 2 record (untimed day entry).

  Format:
  - Offset 0 (word): day number
  - Offset 2 (word): display time or 0xFFFF for default
  - Offset 4 (byte): attributes
  - Offset 5 (byte): entry code
  - Offset 6 (byte): text style
  - Offset 7 (qstr): text
  - Optional: alarm part
  - Optional: memo part
  """
  def parse_untimed_entry(data, record) when is_binary(data) do
    with {:ok, day_number, _} <- Parser.read_u16(data, 0),
         {:ok, display_time, _} <- Parser.read_u16(data, 2),
         {:ok, attributes, _} <- Parser.read_u8(data, 4),
         {:ok, entry_code, _} <- Parser.read_u8(data, 5),
         {:ok, text_style, _} <- Parser.read_u8(data, 6),
         {:ok, text, text_len} <- Parser.read_qstr(data, 7) do

      attrs = parse_attributes(attributes)
      offset_after_text = 7 + text_len

      # Parse optional alarm
      {alarm, offset_after_alarm} =
        if attrs.has_alarm do
          case parse_alarm(data, offset_after_text) do
            {:ok, alarm_data, alarm_len} ->
              {alarm_data, offset_after_text + alarm_len}
            _ ->
              {nil, offset_after_text}
          end
        else
          {nil, offset_after_text}
        end

      # Parse optional memo
      memo =
        if attrs.has_memo do
          case parse_memo(data, offset_after_alarm) do
            {:ok, memo_data, _memo_len} -> memo_data
            _ -> nil
          end
        else
          nil
        end

      parsed = %{
        type: :untimed_entry,
        day_number: day_number,
        display_time: if(display_time == 0xFFFF, do: :default, else: display_time),
        entry_code: entry_code,
        text: text,
        text_style: parse_text_style(text_style),
        attributes: attrs,
        alarm: alarm,
        memo: memo
      }

      {:ok, Map.put(record, :parsed, parsed)}
    end
  end

  @doc """
  Parses a type 3 record (anniversary).

  Format:
  - Offset 0 (word): day number
  - Offset 2 (word): display time or 0xFFFF for default
  - Offset 4 (byte): attributes
  - Offset 5 (byte): entry code
  - Offset 6 (word): start year (-30000 to 2049, 0 means none)
  - Offset 8 (byte): bit 0: show base year, bit 1: show elapsed years
  - Offset 9 (byte): text style
  - Offset 10 (qstr): text
  - Optional: alarm part
  - Optional: memo part
  """
  def parse_anniversary(data, record) when is_binary(data) do
    with {:ok, day_number, _} <- Parser.read_u16(data, 0),
         {:ok, display_time, _} <- Parser.read_u16(data, 2),
         {:ok, attributes, _} <- Parser.read_u8(data, 4),
         {:ok, entry_code, _} <- Parser.read_u8(data, 5),
         {:ok, start_year, _} <- Parser.read_i16(data, 6),
         {:ok, year_flags, _} <- Parser.read_u8(data, 8),
         {:ok, text_style, _} <- Parser.read_u8(data, 9),
         {:ok, text, text_len} <- Parser.read_qstr(data, 10) do

      attrs = parse_attributes(attributes)
      offset_after_text = 10 + text_len

      # Parse optional alarm
      {alarm, offset_after_alarm} =
        if attrs.has_alarm do
          case parse_alarm(data, offset_after_text) do
            {:ok, alarm_data, alarm_len} ->
              {alarm_data, offset_after_text + alarm_len}
            _ ->
              {nil, offset_after_text}
          end
        else
          {nil, offset_after_text}
        end

      # Parse optional memo
      memo =
        if attrs.has_memo do
          case parse_memo(data, offset_after_alarm) do
            {:ok, memo_data, _memo_len} -> memo_data
            _ -> nil
          end
        else
          nil
        end

      parsed = %{
        type: :anniversary,
        day_number: day_number,
        display_time: if(display_time == 0xFFFF, do: :default, else: display_time),
        entry_code: entry_code,
        start_year: if(start_year == 0, do: nil, else: start_year),
        show_base_year: (year_flags &&& 0x01) != 0,
        show_elapsed_years: (year_flags &&& 0x02) != 0,
        text: text,
        text_style: parse_text_style(text_style),
        attributes: attrs,
        alarm: alarm,
        memo: memo
      }

      {:ok, Map.put(record, :parsed, parsed)}
    end
  end

  @doc """
  Parses a type 4 record (to-do entry).

  Format:
  - Offset 0 (word): day number to display from, or when crossed out, or 0xFFFF if undated
  - Offset 2 (word): time in minutes past midnight
  - Offset 4 (byte): attributes
  - Offset 5 (byte): entry code
  - Offset 6 (word): day number to be done by, or 0xFFFF if undated
  - Offset 8 (byte): internal code for to-do list
  - Offset 9 (byte): bits 0-3: priority-1, bits 4-7: date display mode
  - Offset 10 (long): position in manual order
  - Offset 14 (byte): text style
  - Offset 15 (qstr): text
  - Optional: alarm part
  - Optional: memo part
  """
  def parse_todo_entry(data, record) when is_binary(data) do
    with {:ok, day_number, _} <- Parser.read_u16(data, 0),
         {:ok, time_minutes, _} <- Parser.read_u16(data, 2),
         {:ok, attributes, _} <- Parser.read_u8(data, 4),
         {:ok, entry_code, _} <- Parser.read_u8(data, 5),
         {:ok, due_day, _} <- Parser.read_u16(data, 6),
         {:ok, todo_list_code, _} <- Parser.read_u8(data, 8),
         {:ok, priority_flags, _} <- Parser.read_u8(data, 9),
         {:ok, manual_position, _} <- Parser.read_u32(data, 10),
         {:ok, text_style, _} <- Parser.read_u8(data, 14),
         {:ok, text, text_len} <- Parser.read_qstr(data, 15) do

      attrs = parse_attributes(attributes)
      priority = (priority_flags &&& 0x0F) + 1
      date_display_mode = priority_flags >>> 4

      offset_after_text = 15 + text_len

      # Parse optional alarm
      {alarm, offset_after_alarm} =
        if attrs.has_alarm do
          case parse_alarm(data, offset_after_text) do
            {:ok, alarm_data, alarm_len} ->
              {alarm_data, offset_after_text + alarm_len}
            _ ->
              {nil, offset_after_text}
          end
        else
          {nil, offset_after_text}
        end

      # Parse optional memo
      memo =
        if attrs.has_memo do
          case parse_memo(data, offset_after_alarm) do
            {:ok, memo_data, _memo_len} -> memo_data
            _ -> nil
          end
        else
          nil
        end

      parsed = %{
        type: :todo,
        day_number: if(day_number == 0xFFFF, do: nil, else: day_number),
        time_minutes: time_minutes,
        due_day: if(due_day == 0xFFFF, do: nil, else: due_day),
        todo_list_code: todo_list_code,
        priority: priority,
        date_display_mode: parse_date_display_mode(date_display_mode),
        manual_position: manual_position,
        entry_code: entry_code,
        text: text,
        text_style: parse_text_style(text_style),
        attributes: attrs,
        alarm: alarm,
        memo: memo
      }

      {:ok, Map.put(record, :parsed, parsed)}
    end
  end

  @doc """
  Parses a type 5 record (repeat information).
  """
  def parse_repeat_info(data, record) when is_binary(data) do
    with {:ok, repeat_type_byte, _} <- Parser.read_u8(data, 0),
         {:ok, interval, _} <- Parser.read_u8(data, 1),
         {:ok, end_day, _} <- Parser.read_u16(data, 2),
         {:ok, entry_type, _} <- Parser.read_u8(data, 4) do

      repeat_type = repeat_type_byte &&& 0x07
      show_next_only = (repeat_type_byte &&& 0x08) != 0

      # Parse repeat-type-specific data and associated entry position
      {repeat_details, entry_position, suppressed_offset} =
        case repeat_type do
          0 -> # Daily
            {:ok, pos, _} = Parser.read_u32(data, 5)
            {%{type: :daily}, pos, 9}

          1 -> # Weekly
            {:ok, days, _} = Parser.read_u8(data, 5)
            {:ok, first_day, _} = Parser.read_u8(data, 6)
            {:ok, pos, _} = Parser.read_u32(data, 7)
            {%{type: :weekly, days: days, first_day: first_day}, pos, 11}

          2 -> # Monthly by date
            {:ok, dates, _} = Parser.read_u32(data, 5)
            {:ok, pos, _} = Parser.read_u32(data, 9)
            {%{type: :monthly_by_date, dates: dates}, pos, 13}

          3 -> # Monthly by day
            {:ok, first, _} = Parser.read_u8(data, 5)
            {:ok, second, _} = Parser.read_u8(data, 6)
            {:ok, third, _} = Parser.read_u8(data, 7)
            {:ok, fourth, _} = Parser.read_u8(data, 8)
            {:ok, last, _} = Parser.read_u8(data, 9)
            {:ok, pos, _} = Parser.read_u32(data, 10)
            {%{type: :monthly_by_day, first: first, second: second, third: third, fourth: fourth, last: last}, pos, 14}

          4 -> # Annually
            {:ok, pos, _} = Parser.read_u32(data, 5)
            {%{type: :annually}, pos, 9}

          _ ->
            {%{type: :unknown}, 0, 5}
        end

      # Parse suppressed days (sequence of words)
      suppressed_days = parse_suppressed_days(data, suppressed_offset)

      parsed = %{
        type: :repeat,
        repeat_details: repeat_details,
        interval: interval + 1,
        end_day: if(end_day == 0xFFFF, do: nil, else: end_day),
        show_next_only: show_next_only,
        entry_type: entry_type,
        entry_position: entry_position,
        suppressed_days: suppressed_days
      }

      {:ok, Map.put(record, :parsed, parsed)}
    end
  end

  defp parse_suppressed_days(data, offset) do
    remaining_bytes = byte_size(data) - offset

    if remaining_bytes >= 2 and rem(remaining_bytes, 2) == 0 do
      num_days = div(remaining_bytes, 2)

      0..(num_days - 1)
      |> Enum.map(fn i ->
        {:ok, day, _} = Parser.read_u16(data, offset + i * 2)
        day
      end)
    else
      []
    end
  end

  @doc """
  Parses a type 9 record (to-do list definition).
  """
  def parse_todo_list(data, record) when is_binary(data) do
    with {:ok, marker, _} <- Parser.read_u8(data, 0),
         {:ok, internal_code, _} <- Parser.read_u8(data, 1),
         {:ok, name, _} <- Parser.read_cstr(data, 2) do

      # Additional fields at fixed offsets
      {:ok, code_check, _} = Parser.read_u8(data, 19)
      {:ok, settings, _} = Parser.read_u8(data, 20)
      {:ok, display_flags, _} = Parser.read_u8(data, 21)
      {:ok, default_position, _} = Parser.read_u16(data, 22)
      {:ok, default_days_warning, _} = Parser.read_u8(data, 24)
      {:ok, default_entry_code, _} = Parser.read_u8(data, 25)
      {:ok, default_alarm_on, _} = Parser.read_u8(data, 26)
      {:ok, default_alarm_days, _} = Parser.read_u8(data, 27)
      {:ok, default_alarm_time, _} = Parser.read_u16(data, 28)
      {:ok, default_alarm_sound, _} = Parser.read_qstr(data, 30)
      {:ok, default_text_style, _} = Parser.read_u8(data, 40)

      parsed = %{
        type: :todo_list,
        marker: marker,
        internal_code: internal_code,
        name: name,
        code_check: code_check,
        max_priority_shown: settings &&& 0x0F,
        sort_order: parse_sort_order((settings >>> 4) &&& 0x03),
        display_crossed_out_tv: (settings &&& 0x40) != 0,
        display_crossed_out_other: (settings &&& 0x80) != 0,
        bullet_with_numbers: (display_flags &&& 0x01) != 0,
        display_in_other_views: (display_flags &&& 0x02) != 0,
        entries_dated_by_default: (display_flags &&& 0x04) != 0,
        default_position: default_position,
        default_days_warning: default_days_warning,
        default_entry_code: default_entry_code,
        default_alarm_on: default_alarm_on == 1,
        default_alarm_days: default_alarm_days,
        default_alarm_time: default_alarm_time,
        default_alarm_sound: default_alarm_sound,
        default_text_style: parse_text_style(default_text_style)
      }

      {:ok, Map.put(record, :parsed, parsed)}
    end
  end

  @doc """
  Parses type 6 record (anonymous data).

  These records are ignored by Agenda but preserved when merging.
  Applications converting between formats can use these for extra data.
  """
  def parse_anonymous_data(_data, record) do
    parsed = %{
      type: :anonymous_data,
      note: "Preserved for format conversion compatibility"
    }
    {:ok, Map.put(record, :parsed, parsed)}
  end

  @doc """
  Parses type 8 record (entry code descriptive record).

  Series 3c and Siena only. Provides descriptions for entry codes.
  Format: version byte (0) followed by subrecords describing each entry code.
  """
  def parse_entry_code_descriptive(data, record) when is_binary(data) do
    with {:ok, version, _} <- Parser.read_u8(data, 0) do
      # Parse subrecords (each has: code byte, flags byte, description text)
      # For now, just acknowledge it exists
      parsed = %{
        type: :entry_code_descriptive,
        version: version,
        note: "Entry code descriptions (Series 3c/Siena)"
      }
      {:ok, Map.put(record, :parsed, parsed)}
    end
  end

  @doc """
  Parses descriptive records (types 10-14).
  """
  def parse_descriptive_record(_data, record) do
    # For now, just mark them as descriptive
    # Full parsing can be added later if needed
    parsed = %{
      type: :descriptive,
      subtype: record.type
    }
    {:ok, Map.put(record, :parsed, parsed)}
  end

  # Helper functions

  defp parse_attributes(byte) do
    %{
      is_single_entry: (byte &&& 0x01) != 0,
      is_pending: (byte &&& 0x02) != 0,
      shown_in_year_view: (byte &&& 0x04) != 0,
      has_alarm: (byte &&& 0x08) == 0,  # Note: bit CLEAR means alarm present
      has_memo: (byte &&& 0x10) == 0    # Note: bit CLEAR means memo present
    }
  end

  defp parse_text_style(byte) do
    %{
      bold: (byte &&& 0x01) != 0,
      underlined: (byte &&& 0x02) != 0,
      italic: (byte &&& 0x20) != 0
    }
  end

  defp parse_date_display_mode(mode) do
    case mode do
      0 -> :automatic
      1 -> :show_date
      2 -> :show_days_to_go
      3 -> :due_date_not_shown
      _ -> :unknown
    end
  end

  defp parse_sort_order(order) do
    case order do
      0 -> :date_first
      1 -> :priority_first
      2 -> :manual
      _ -> :unknown
    end
  end

  defp parse_alarm(data, offset) do
    # Alarm format: 2 bytes alarm time + 9 bytes sound name (qstr padded with zeros)
    # Total size is 11 bytes
    if offset + 11 <= byte_size(data) do
      with {:ok, alarm_time, _} <- Parser.read_u16(data, offset),
           {:ok, sound_name, _} <- Parser.read_qstr(data, offset + 2) do

        # Interpret special sound codes
        sound_description = case sound_name do
          <<1>> -> "Rings"
          <<2>> -> "Chimes"
          <<16>> -> "Silent"
          "" -> "Default"
          name when is_binary(name) ->
            # Try to format as text, removing padding zeros
            name
            |> :binary.bin_to_list()
            |> Enum.take_while(&(&1 != 0))
            |> :binary.list_to_bin()
        end

        alarm = %{
          minutes_before: alarm_time,
          sound_name: sound_name,
          sound_description: sound_description
        }

        {:ok, alarm, 11}
      end
    else
      {:error, :insufficient_data}
    end
  end

  defp parse_memo(_data, _offset) do
    # Memo parsing is complex (involves Word format)
    # For now, just skip it
    {:error, :not_implemented}
  end
end
