defmodule RecurseVerify.Bundle do
  @moduledoc """
  Reading a bundle's members without following links (spec/07 §1, r2
  ruling 3).

  A bundle is a directory, and nothing outside it is read. The simplest
  rule that keeps that promise is the one written here: every path
  component below the bundle root is `lstat`ed before anything is read,
  and a symbolic link anywhere on the way — the member itself, `cas/`,
  a shard, `kinds/` — makes the member **absent**. No canonicalisation,
  no containment check, no story about the link moving between the
  check and the read: a link is never followed, inside or outside the
  bundle, so where it points is not a question this tool asks.

  A member that exists but cannot be read is absent too, for the same
  reason a missing one is: the run reports what it could not read rather
  than stopping on it.

  The bundle root itself, `--prior` and `--trust-file` are the reader's
  own paths and are opened as given.
  """

  @doc """
  Read the member at `parts` below `root`: `{:ok, bytes}` or `:absent`.
  """
  @spec read(Path.t(), [String.t()]) :: {:ok, binary()} | :absent
  def read(root, parts) when is_list(parts) and parts != [] do
    with :ok <- no_links(root, parts, :regular),
         {:ok, bytes} <- File.read(Path.join([root | parts])) do
      {:ok, bytes}
    else
      _ -> :absent
    end
  end

  @doc """
  The names of the entries of type `type` (`:regular` or `:directory`)
  directly under the member directory at `parts`, sorted by byte order.
  `[]` when the directory is absent, is a link, or cannot be listed;
  entries that are links, or of another type, are left out.
  """
  @spec list(Path.t(), [String.t()], :regular | :directory) :: [String.t()]
  def list(root, parts, type) when is_list(parts) and parts != [] do
    dir = Path.join([root | parts])

    with :ok <- no_links(root, parts, :directory),
         {:ok, names} <- File.ls(dir) do
      names
      |> Enum.sort()
      |> Enum.filter(fn name -> type_of(Path.join(dir, name)) == type end)
    else
      _ -> []
    end
  end

  # Every component below the root, in order: the intermediate ones must
  # be directories and the last must be `last`, each seen through `lstat`
  # so that a link is a link and not what it points at.
  defp no_links(root, parts, last) do
    n = length(parts)

    parts
    |> Enum.with_index(1)
    |> Enum.reduce_while(:ok, fn {_part, i}, :ok ->
      want = if i == n, do: last, else: :directory

      if type_of(Path.join([root | Enum.take(parts, i)])) == want,
        do: {:cont, :ok},
        else: {:halt, :absent}
    end)
  end

  defp type_of(path) do
    case File.lstat(path) do
      {:ok, %File.Stat{type: type}} -> type
      {:error, _} -> :absent
    end
  end
end
