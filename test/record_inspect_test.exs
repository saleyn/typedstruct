defmodule RecordInspectTest.Person do
  use TypedStruct

  typedrecord :person do
    field :name, String.t()
    field :age, integer()
  end
end

defmodule RecordInspectTest do
  # Replaces the global Inspect.Tuple implementation, so tests must not run concurrently.
  use ExUnit.Case

  require RecordInspectTest.Person

  alias RecordInspectTest.Person

  setup do
    on_exit(fn -> TypedStruct.RecordInspect.install() end)
    :ok
  end

  @samples [
    {},
    {:a},
    {1, 2, 3},
    {:ok, [1, 2, 3]},
    {"a string", %{key: :value}, nil},
    {:deep, {:deeper, {:deepest, Enum.to_list(1..30)}}}
  ]

  @opts [
    [],
    [pretty: true],
    [width: 10],
    [pretty: true, width: 20, limit: 3],
    [limit: 2]
  ]

  defp render(term, opts) do
    term
    |> Inspect.Algebra.to_doc(struct(Inspect.Opts, opts))
    |> Inspect.Algebra.format(80)
    |> IO.iodata_to_binary()
  end

  test "installed when the application starts" do
    assert TypedStruct.RecordInspect.installed?()

    assert inspect(Person.person(name: "Alice", age: 30)) ==
             ~s|RecordInspectTest.Person.person(name: "Alice", age: 30)|
  end

  test "restore reloads the original Inspect.Tuple" do
    assert :ok = TypedStruct.RecordInspect.restore()
    refute TypedStruct.RecordInspect.installed?()
    assert inspect(Person.person(name: "Alice", age: 30)) == ~s|{:person, "Alice", 30}|

    assert :ok = TypedStruct.RecordInspect.install()
    assert TypedStruct.RecordInspect.installed?()
    assert inspect(Person.person(name: "Alice", age: 30)) =~ "person(name:"
  end

  test "install and restore are idempotent" do
    assert :ok = TypedStruct.RecordInspect.install()
    assert :ok = TypedStruct.RecordInspect.install()
    assert :ok = TypedStruct.RecordInspect.restore()
    assert :ok = TypedStruct.RecordInspect.restore()
    refute TypedStruct.RecordInspect.installed?()
  end

  test "non-record tuples render exactly as the stdlib does" do
    for opts <- @opts, tuple <- @samples do
      TypedStruct.RecordInspect.restore()
      expected = render(tuple, opts)

      TypedStruct.RecordInspect.install()
      actual = render(tuple, opts)

      assert actual == expected, "opts=#{inspect(opts)} tuple=#{inspect(tuple)}"
    end
  end

  test "empty tuple does not crash" do
    assert inspect({}) == "{}"
  end
end
