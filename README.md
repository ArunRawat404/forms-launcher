# forms-launcher

Open Oracle E-Business Suite (EBS) Forms on Linux.

When you open a form in EBS, the browser downloads a file called
`frmservlet`. forms-launcher opens your EBS login page, waits for that
download and starts it with Java 8 and the OpenWebStart engine.

## Requirements

- Java 8 (OpenJDK 8 or Temurin 8)
- [OpenWebStart](https://openwebstart.com/), installed in `/opt/OpenWebStart`

## Configure

Create `~/.config/forms-launcher/config`:

```sh
FL_INSTANCES="prod=https://ebs.example.com:8000/"
```

See `config.example` for all settings.

## Use

```sh
bin/forms-launcher              # open the default instance and start Forms
bin/forms-launcher run FILE     # start a downloaded file
bin/forms-launcher wait         # wait for the next download
```

## License

[MIT](LICENSE)
