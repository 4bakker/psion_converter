defmodule PsionConverter.AgendaFormatter do
  @moduledoc """
  Formats parsed Agenda entries into human-readable text.

  Converts day numbers to dates, times to HH:MM format,
  and organizes entries by date for easy reading.
  """

  import Bitwise

  @doc """
  Formats a list of parsed records into human-readable text.

  Returns a formatted string with all entries organized by date.
  """
  def format_records(records) do
    # Filter and sort entries
    entries = records
    |> Enum.filter(fn r -> Map.has_key?(r, :parsed) end)
    |> Enum.filter(fn r -> r.parsed.type in [:timed_entry, :untimed_entry, :anniversary, :todo] end)
    |> Enum.sort_by(&entry_sort_key/1)

    # Group by date
    grouped = Enum.group_by(entries, &extract_date/1)

    # Format each date group
    grouped
    |> Enum.sort_by(fn {date, _} -> date end)
    |> Enum.map(fn {date, date_entries} ->
      format_date_group(date, date_entries)
    end)
    |> Enum.join("\n\n")
  end

  @doc """
  Formats a single record into human-readable text.
  """
  def format_record(%{parsed: parsed} = _record) do
    case parsed.type do
      :timed_entry -> format_timed_entry(parsed)
      :untimed_entry -> format_untimed_entry(parsed)
      :anniversary -> format_anniversary(parsed)
      :todo -> format_todo(parsed)
      :todo_list -> format_todo_list(parsed)
      :repeat -> format_repeat(parsed)
      _ -> format_unknown(parsed)
    end
  end

  def format_record(_), do: ""

  # Private formatting functions

  defp format_date_group(date, entries) do
    header = "=== #{format_date(date)} ==="

    formatted_entries = entries
    |> Enum.map(&format_record/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.join("\n")

    if formatted_entries == "" do
      header
    else
      "#{header}\n#{formatted_entries}"
    end
  end

  defp format_timed_entry(entry) do
    time = format_time(entry.time_minutes)
    duration = format_duration(entry.duration_minutes)
    text = format_text(entry.text)
    style = format_style_inline(entry.text_style)

    base = "#{time} [TIMED] #{text}#{style} (#{duration})"

    base
    |> append_alarm(entry.alarm)
    |> append_repeat_status(entry.attributes)
  end

  defp format_untimed_entry(entry) do
    text = format_text(entry.text)
    style = format_style_inline(entry.text_style)

    base = "[UNTIMED] #{text}#{style}"

    base
    |> append_alarm(entry.alarm)
    |> append_repeat_status(entry.attributes)
  end

  defp format_anniversary(entry) do
    text = format_text(entry.text)
    style = format_style_inline(entry.text_style)

    year_info = format_anniversary_years(entry)

    base = "[ANNIVERSARY] #{text}#{style}#{year_info}"

    base
    |> append_alarm(entry.alarm)
    |> append_repeat_status(entry.attributes)
  end

  defp format_todo(entry) do
    text = format_text(entry.text)
    style = format_style_inline(entry.text_style)
    priority = entry.priority

    status = if entry.attributes.is_pending, do: "", else: " [DONE]"

    due_info = case entry.due_day do
      nil -> ""
      day -> ", Due: #{format_date(day)}"
    end

    base = "[TODO#{status}] #{text}#{style} (Priority: #{priority}#{due_info})"

    base
    |> append_alarm(entry.alarm)
    |> append_repeat_status(entry.attributes)
  end

  defp format_todo_list(list) do
    """
    [TODO LIST: #{format_text(list.name)}]
      Internal code: #{list.internal_code}
      Sort order: #{list.sort_order}
      Display in other views: #{list.display_in_other_views}
    """
  end

  defp format_repeat(repeat) do
    details = repeat.repeat_details
    interval = repeat.interval

    type_str = case details.type do
      :daily -> "every #{if interval == 1, do: "day", else: "#{interval} days"}"
      :weekly ->
        days = format_weekly_days(details.days)
        "every #{if interval == 1, do: "week", else: "#{interval} weeks"} on #{days}"
      :monthly_by_date ->
        "every #{if interval == 1, do: "month", else: "#{interval} months"} on date(s)"
      :monthly_by_day ->
        "every #{if interval == 1, do: "month", else: "#{interval} months"} by day"
      :annually ->
        "every #{if interval == 1, do: "year", else: "#{interval} years"}"
      _ -> "unknown repeat pattern"
    end

    end_str = case repeat.end_day do
      nil -> ""
      day -> " until #{format_date(day)}"
    end

    next_only = if repeat.show_next_only, do: " (next occurrence only)", else: ""

    "[REPEAT: #{type_str}#{end_str}#{next_only}]"
  end

  defp format_unknown(parsed) do
    "[#{parsed.type}]"
  end

  # Helper functions

  defp entry_sort_key(%{parsed: parsed}) do
    date = case parsed.type do
      :timed_entry -> parsed.day_number
      :untimed_entry -> parsed.day_number
      :anniversary -> parsed.day_number
      :todo -> parsed.day_number || 99999
      _ -> 99999
    end

    time = case parsed.type do
      :timed_entry -> parsed.time_minutes
      :untimed_entry ->
        case parsed.display_time do
          :default -> 0
          time -> time
        end
      :todo -> parsed.time_minutes
      _ -> 0
    end

    type_order = case parsed.type do
      :timed_entry -> 1
      :untimed_entry -> 2
      :anniversary -> 3
      :todo -> 4
      _ -> 5
    end

    {date, type_order, time}
  end

  defp extract_date(%{parsed: parsed}) do
    case parsed.type do
      :timed_entry -> parsed.day_number
      :untimed_entry -> parsed.day_number
      :anniversary -> parsed.day_number
      :todo -> parsed.day_number || 0
      _ -> 0
    end
  end

  defp format_date(day_number) when is_integer(day_number) do
    # Day number is days since 1970-01-01 for Series 3a agenda files
    # (Note: Series 3t uses 1900-01-01, but Series 3a/3c use 1970-01-01)
    base_date = ~D[1970-01-01]
    date = Date.add(base_date, day_number)
    Date.to_string(date)
  end

  defp format_date(_), do: "Undated"

  defp format_time(minutes) when is_integer(minutes) do
    hours = div(minutes, 60)
    mins = rem(minutes, 60)
    "#{String.pad_leading(Integer.to_string(hours), 2, "0")}:#{String.pad_leading(Integer.to_string(mins), 2, "0")}"
  end

  defp format_time(_), do: "??:??"

  defp format_duration(minutes) when is_integer(minutes) do
    cond do
      minutes < 60 ->
        "#{minutes} min"
      rem(minutes, 60) == 0 ->
        "#{div(minutes, 60)} hr"
      true ->
        hours = div(minutes, 60)
        mins = rem(minutes, 60)
        "#{hours} hr #{mins} min"
    end
  end

  defp format_duration(_), do: "?"

  defp format_text(binary) when is_binary(binary) do
    # Try to convert to UTF-8 string, replacing invalid sequences
    case :unicode.characters_to_binary(binary, :latin1, :utf8) do
      result when is_binary(result) -> result
      _ -> inspect(binary)
    end
  end

  defp format_text(_), do: ""

  defp format_style_inline(%{bold: bold, underlined: underlined, italic: italic}) do
    styles = []
    styles = if bold, do: ["bold" | styles], else: styles
    styles = if underlined, do: ["underlined" | styles], else: styles
    styles = if italic, do: ["italic" | styles], else: styles

    if styles == [] do
      ""
    else
      " [" <> Enum.join(Enum.reverse(styles), ", ") <> "]"
    end
  end

  defp format_anniversary_years(entry) do
    parts = []

    parts = if entry.start_year && entry.show_base_year do
      ["started #{entry.start_year}" | parts]
    else
      parts
    end

    parts = if entry.start_year && entry.show_elapsed_years do
      # We'd need the current year to calculate elapsed years
      # For now, just note that elapsed years should be shown
      ["show elapsed years" | parts]
    else
      parts
    end

    if parts == [] do
      ""
    else
      " (" <> Enum.join(Enum.reverse(parts), ", ") <> ")"
    end
  end

  defp append_alarm(text, nil), do: text
  defp append_alarm(text, alarm) do
    # Use sound_description if available (from improved parsing), otherwise format sound_name
    sound = if Map.has_key?(alarm, :sound_description) do
      case alarm.sound_description do
        desc when desc in ["Rings", "Chimes", "Silent", "Default"] -> " (#{String.downcase(desc)})"
        "" -> ""
        desc -> " (#{desc})"
      end
    else
      # Fallback for older format
      if alarm.sound_name == "" or alarm.sound_name == <<1>> or alarm.sound_name == <<2>> or alarm.sound_name == <<16>> do
        case alarm.sound_name do
          <<1>> -> " (rings)"
          <<2>> -> " (chimes)"
          <<16>> -> " (silent)"
          _ -> ""
        end
      else
        sound_name = format_text(alarm.sound_name)
        " (#{sound_name})"
      end
    end

    alarm_text = format_alarm_time(alarm.minutes_before)
    "#{text}\n  Alarm: #{alarm_text}#{sound}"
  end

  defp format_alarm_time(minutes) when is_integer(minutes) do
    cond do
      minutes == 0 -> "at time of event"
      minutes < 60 -> "#{minutes} min before"
      minutes == 60 -> "1 hour before"
      minutes < 1440 -> "#{div(minutes, 60)} hours before"
      rem(minutes, 1440) == 0 -> "#{div(minutes, 1440)} days before"
      true ->
        days = div(minutes, 1440)
        hours = div(rem(minutes, 1440), 60)
        "#{days} days #{hours} hours before"
    end
  end

  defp append_repeat_status(text, attributes) do
    if attributes.is_single_entry do
      text
    else
      "#{text} [REPEATING]"
    end
  end

  defp format_weekly_days(days_byte) when is_integer(days_byte) do
    day_names = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    0..6
    |> Enum.filter(fn i -> (days_byte &&& (1 <<< i)) != 0 end)
    |> Enum.map(fn i -> Enum.at(day_names, i) end)
    |> Enum.join(", ")
  end

  defp format_weekly_days(_), do: "?"
end
