# Kinetic Descent: Instructions for AI Assistants

**Read section 0 ("Direction Lock") of [GDD.md](GDD.md) before planning or changing anything.** Then read the sections about the systems you will touch.

- `GDD.md` is the source of truth for design. It outranks `VERTICAL_SLICES.md`, which is the original build plan and describes mechanics that are not in the game.
- Ask the project owner before adding, removing or replacing a mechanic, input, enemy, Overclock or objective, or changing a rule in section 0.2.
- Run every new idea through the test in section 0.3.
- Update `GDD.md` in the same pull request as any change to behavior or numbers.
- If the code and `GDD.md` disagree, report it instead of picking one.

## Run the tests

```
godot --headless --fixed-fps 60 --path . res://tests/run_tests.tscn
```

Use the path to your Godot 4.8 executable if `godot` is not a command on your computer.
