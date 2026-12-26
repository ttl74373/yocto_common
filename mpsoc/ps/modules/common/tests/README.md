# Common module test CLI

`module_test_cli.py` implements the standard register write/read/verify CLI
(`--device-tree`, `--base`, `--count`, `--no-restore`, `--uio-dev`, `--devmem`,
`--simulate`).

A module test script only loads its adapter and calls:

```python
from module_test_cli import run_module_test_cli

def main(argv=None):
    return run_module_test_cli(my_module, argv)
```
