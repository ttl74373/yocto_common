# Common module host scripts

`module_helpers.sh` is sourced automatically by `modules.sh` for enabled
systems and provides `mpsoc_module_ssh_run <module> <label> <target> [args]`.
A module script is typically just:

```bash
mpsoc_my_module_run() {
  mpsoc_module_ssh_run my_module "counter example" "$@"
}
```
