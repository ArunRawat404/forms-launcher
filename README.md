# forms-launcher

Open Oracle E-Business Suite (EBS) Forms on Linux.

When you open a form in EBS, the browser downloads a file called
`frmservlet`. forms-launcher starts it with Java 8 and the OpenWebStart
engine.

## Requirements

- Java 8 (OpenJDK 8)
- [OpenWebStart](https://openwebstart.com/), installed in `/opt/OpenWebStart`

## Use

```sh
bin/forms-launcher ~/Downloads/frmservlet
```

## License

[MIT](LICENSE)
