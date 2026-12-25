# Paseo

Paseo starts the same tools, and a tool started by Paseo reads its own configuration. So the kit installed for a tool is already there in an agent that Paseo runs. Paseo adds no instructions of its own and has no skills folder.

```sh
bin/kit install --target paseo
```

This adds one thing: the skill `kit-host-paseo`, which tells an agent how to start, follow and close helper agents through Paseo. Because Paseo has no skills folder, the skill goes into the skills folder of each tool the kit is installed for, so it is also listed in sessions that Paseo did not start; its description says when it applies.

Install it only if you run helpers through Paseo.
