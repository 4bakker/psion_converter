defmodule PsionConverter.WordTextSection do
  @moduledoc """
  Utility functions for working with Word file text content.

  Used for formatting paragraphs from Psion 3a Word files.
  """

  @doc """
  Joins paragraphs with newlines to create a single text string.
  """
  def paragraphs_to_text(paragraphs) when is_list(paragraphs) do
    Enum.join(paragraphs, "\n")
  end
end
