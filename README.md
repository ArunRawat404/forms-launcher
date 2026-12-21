# forms-launcher

Open Oracle E-Business Suite (EBS) Forms on Linux.

When you open a form in EBS, the browser downloads a file called
`frmservlet`. forms-launcher opens your EBS login page, waits for that
download and starts it with Java 8 and the OpenWebStart engine.

## Install

```sh
./install.sh
```

The installer sets up Java 8 and OpenWebStart with your package manager,
installs `forms-launcher` into `~/.local/bin`, makes it the handler for Forms
downloads and creates your config file. Remove it with `./uninstall.sh`.

## Configure

Settings live in `~/.config/forms-launcher/config`:

```sh
FL_INSTANCES="prod=https://ebs.example.com:8000/"
```

See `config.example` for all settings.

## Use

```sh
forms-launcher              # open the default instance and start Forms
forms-launcher run FILE     # start a downloaded file
forms-launcher wait         # wait for the next download
forms-launcher last         # start the newest download already on disk
forms-launcher list         # show configured instances
forms-launcher doctor       # check the installation
forms-launcher clean        # delete old Forms downloads
```

## License

[MIT](LICENSE)
