# Psion Converter

A command-line tool to convert Psion 3a files to readable text formats.

**GitHub Repository:** [https://github.com/4bakker/psion_converter](https://github.com/4bakker/psion_converter)

## Features

- Extracts plain text from Psion 3a Word documents
- Converts Agenda files to formatted entries
- Converts Spreadsheet files to text tables
- Support for Psion 5 format files (with section table parsing)
- Command-line interface for easy conversion
- Output to stdout or file
- Recursive directory conversion

## Installation

### Building from Source

Requires Elixir 1.18+ installed on your system.

```bash
cd psion_converter
mix deps.get
mix escript.build
```

This creates an executable `psion_converter` in the current directory.

## Usage

### Basic Usage

Convert Psion files and output to stdout:

```bash
./psion_converter document.WRD
./psion_converter agenda.AGN
./psion_converter spreadsheet.SPR
```

### Save to File

Convert and save to a text file:

```bash
./psion_converter -o output.txt document.WRD
./psion_converter -o agenda.txt agenda.AGN
./psion_converter -o data.txt spreadsheet.SPR
```

Or use shell redirection:

```bash
./psion_converter document.WRD > output.txt
```

### Recursive Directory Conversion

Convert all Psion files in a directory:

```bash
./psion_converter -r /path/to/psion/files -o all_files.txt
./psion_converter --recursive-dir ./my_files --output combined.txt
```

### Help

Display help message:

```bash
./psion_converter --help
```

## File Format Support

### Word Files (.WRD)

Psion 3a Word files are identified by the "PSIONWPDATAFILE" signature at the beginning of the file. The converter extracts text by scanning for printable ASCII characters and recognizing paragraph separators (0x06 byte).

Psion 5 files use a more structured format with UIDs and section tables. The converter parses:
- Header section with UID validation
- Section table to locate text section
- UTF-8 encoded text with layout information

### Agenda Files (.AGN)

Agenda files contain appointment and event data. The converter parses:
- Daily appointments with times and descriptions
- Todo entries with priorities
- Anniversary/event records
- Formatted output with dates and times

### Spreadsheet Files (.SPR)

Spreadsheet files contain cell data in a grid format. The converter parses:
- Cell values (numbers, text)
- Formula results (calculated values)
- Formatted output as text tables with column headers (A, B, C, etc.) and row numbers

## Implementation Details

The converter is written in pure Elixir and implements the binary format parsing from scratch, based on the psiconv C library's documentation and reverse engineering of actual files.

### Architecture

**Shared Utilities:**
- **Parser** - Low-level binary parsing utilities (used by all file types)
- **CLI** - Command-line interface

**Word File Modules:**
- **WordHeader** - File header identification and validation
- **WordSectionTable** - Section table parsing (Psion 5)
- **WordTextSection** - UTF-8 text extraction (Psion 5)
- **WordPsion3aParser** - Text extractor for Psion 3a files

**Agenda File Modules:**
- **AgendaParser** - Agenda file parser
- **AgendaRecord** - Agenda record parsing and formatting
- **AgendaFormatter** - Agenda output formatting

**Spreadsheet File Modules:**
- **SpreadsheetParser** - Spreadsheet file parser
- **SpreadsheetFormatter** - Spreadsheet output formatting as text tables

### Limitations

- Only ASCII text is extracted (extended characters are skipped)
- Formatting information is discarded (plain text only)
- Some control codes may appear in output
- Psion 5 support is partially implemented

## Testing

Run the test suite:

```bash
mix test
```

Tests include:
- Conversion of actual Psion 3a files
- Header identification
- Error handling

## Development

### Project Structure

```
psion_converter/
├── lib/
│   ├── psion_converter.ex              # Main module
│   ├── psion_converter/
│   │   ├── cli.ex                      # CLI interface (shared)
│   │   ├── parser.ex                   # Binary parsing utilities (shared)
│   │   ├── word_header.ex              # Word file header parser
│   │   ├── word_section_table.ex       # Word section table parser
│   │   ├── word_text_section.ex        # Word text section parser (Psion 5)
│   │   ├── word_psion3a_parser.ex      # Word Psion 3a text extractor
│   │   ├── agenda_parser.ex            # Agenda file parser
│   │   ├── agenda_record.ex            # Agenda record parser
│   │   ├── agenda_formatter.ex         # Agenda output formatter
│   │   ├── spreadsheet_parser.ex       # Spreadsheet file parser
│   │   └── spreadsheet_formatter.ex    # Spreadsheet output formatter
├── test/
│   └── psion_converter_test.exs
├── mix.exs
└── README.md
```

### Adding Support for More Formats

To add support for additional sections or file types:

1. Create a new parser module in `lib/psion_converter/`
2. Add the section ID constants to `SectionTable`
3. Update the main `PsionConverter.convert/1` function to handle the new format
4. Add tests in `test/`

## References

This project is built upon the excellent work of:

- **[The Psionics Files](https://www.davros.org/psion/psionics/intro.html)** by Clive D.W. Feather - The foundational specification for Psion file formats
  - [WORD.FMT](https://www.davros.org/psion/psionics/word.fmt) - Word file format specification
  - [AGENDA.FMT](https://www.davros.org/psion/psionics/agenda.fmt) - Agenda file format specification
  - [SPR.FMT](https://www.davros.org/psion/psionics/spr.fmt) - Spreadsheet file format specification
- [psiconv](http://www.frodo.looijaard.name/project/psiconv/) - C library for Psion file formats
- [Psion file format documentation](http://www.frodo.looijaard.name/project/psiconv/formats/) - Additional format documentation

### Acknowledgments

Special thanks to Clive D.W. Feather for creating and maintaining the Psionics Files, which document the internal file formats of Psion Series 3 and 3a machines. These specifications made this project possible.

## License

This project is licensed under the MIT License. See the [LICENSE](LICENSE) file for details.

## Author

Created as part of a project to recover data from Psion 3a Word files.
