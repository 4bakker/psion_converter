defmodule PsionConverter.CLI do
  @moduledoc """
  Command-line interface for the Psion WRD to text converter.
  """

  @doc """
  Main entry point for the escript.
  """
  def main(argv) do
    case parse_args(argv) do
      {:ok, options} ->
        run(options)

      {:error, message} ->
        IO.puts(:stderr, "Error: #{message}")
        print_usage()
        System.halt(1)
    end
  end

  defp parse_args(argv) do
    {parsed, args, invalid} =
      OptionParser.parse(argv,
        strict: [
          output: :string,
          help: :boolean,
          recursive_dir: :string
        ],
        aliases: [
          o: :output,
          h: :help,
          r: :recursive_dir
        ]
      )

    cond do
      parsed[:help] ->
        print_usage()
        System.halt(0)

      invalid != [] ->
        {:error, "Invalid option: #{inspect(invalid)}"}

      parsed[:recursive_dir] && length(args) > 0 ->
        {:error, "Cannot specify both --recursive-dir and an input file"}

      parsed[:recursive_dir] ->
        options = Map.new(parsed)
        {:ok, options}

      length(args) != 1 ->
        {:error, "Exactly one input file must be specified"}

      true ->
        [input_file] = args
        options = Map.new(parsed)
        options = Map.put(options, :input_file, input_file)
        {:ok, options}
    end
  end

  defp run(options) do
    if options[:recursive_dir] do
      run_recursive(options)
    else
      run_single_file(options)
    end
  end

  defp run_single_file(options) do
    input_file = options.input_file

    case File.read(input_file) do
      {:ok, binary} ->
        converter = detect_file_type(input_file)

        case converter.(binary) do
          {:ok, text} ->
            output_text(text, options)
            System.halt(0)

          {:error, reason} ->
            IO.puts(:stderr, "Conversion failed: #{format_error(reason)}")
            System.halt(1)
        end

      {:error, reason} ->
        IO.puts(:stderr, "Failed to read file '#{input_file}': #{:file.format_error(reason)}")
        System.halt(1)
    end
  end

  defp run_recursive(options) do
    directory = options.recursive_dir

    case File.dir?(directory) do
      true ->
        IO.puts(:stderr, "Scanning directory: #{directory}")
        files = find_psion_files(directory)
        IO.puts(:stderr, "Found #{length(files)} files to convert")

        combined_text = process_multiple_files(files)
        output_text(combined_text, options)
        System.halt(0)

      false ->
        IO.puts(:stderr, "Directory not found: #{directory}")
        System.halt(1)
    end
  end

  defp detect_file_type(filename) do
    extension = filename
    |> Path.extname()
    |> String.downcase()

    case extension do
      ".agn" -> &PsionConverter.convert_agenda/1
      ".spr" -> &PsionConverter.convert_spreadsheet/1
      ".wrd" -> &PsionConverter.convert/1
      _ -> &PsionConverter.convert/1  # Default to Word converter
    end
  end

  defp find_psion_files(directory) do
    Path.wildcard(Path.join([directory, "**", "*"]))
    |> Enum.filter(&is_psion_file?/1)
    |> Enum.sort()
  end

  defp is_psion_file?(path) do
    File.regular?(path) &&
    (String.ends_with?(String.upcase(path), ".AGN") ||
     String.ends_with?(String.upcase(path), ".SPR") ||
     String.ends_with?(String.upcase(path), ".WRD"))
  end

  defp process_multiple_files(files) do
    files
    |> Enum.map(&process_file_with_header/1)
    |> Enum.reject(&is_nil/1)
    |> Enum.join("\n\n#{String.duplicate("=", 80)}\n\n")
  end

  defp process_file_with_header(file_path) do
    IO.puts(:stderr, "Converting: #{file_path}")

    case File.read(file_path) do
      {:ok, binary} ->
        converter = detect_file_type(file_path)

        case converter.(binary) do
          {:ok, text} ->
            relative_path = Path.relative_to_cwd(file_path)
            """
            FILE: #{relative_path}
            #{String.duplicate("-", 80)}
            #{String.trim(text)}
            """

          {:error, reason} ->
            IO.puts(:stderr, "  ERROR: #{format_error(reason)}")
            nil
        end

      {:error, reason} ->
        IO.puts(:stderr, "  ERROR: Failed to read file: #{:file.format_error(reason)}")
        nil
    end
  end

  defp output_text(text, %{output: output_file}) do
    case File.write(output_file, text) do
      :ok ->
        :ok

      {:error, reason} ->
        IO.puts(
          :stderr,
          "Failed to write to '#{output_file}': #{:file.format_error(reason)}"
        )

        System.halt(1)
    end
  end

  defp output_text(text, _options) do
    IO.puts(text)
  end

  defp format_error(error) when is_binary(error), do: error
  defp format_error(error) when is_atom(error), do: Atom.to_string(error)
  defp format_error(error), do: inspect(error)

  defp print_usage do
    IO.puts("""
    Psion File Converter

    Usage: psion_converter [options] <input_file>
           psion_converter -r <directory> -o <output_file>

    Converts Psion 3a files to readable text:
      - Word files (.WRD) to plain text
      - Agenda files (.AGN) to formatted entries
      - Spreadsheet files (.SPR) to text tables

    Options:
      -o, --output FILE         Write output to FILE instead of stdout
      -r, --recursive-dir DIR   Recursively convert all AGN, SPR, and WRD files
                                in DIR and combine into one output file
      -h, --help                Show this help message

    Examples:
      Single file conversion:
        psion_converter document.WRD
        psion_converter agenda.AGN
        psion_converter spreadsheet.SPR
        psion_converter -o output.txt document.WRD
        psion_converter document.WRD > output.txt

      Recursive directory conversion:
        psion_converter -r /path/to/psion/files -o all_files.txt
        psion_converter --recursive-dir ./my_files --output combined.txt
    """)
  end
end
