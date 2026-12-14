# nfqws2-mikrotik

Контейнер с **zapret2 (`nfqws2`)** и встроенным веб-интерфейсом **[nfqws2-ui](https://github.com/zemidala/nfqws2-ui)** для роутеров MikroTik (RouterOS 7.21+, `arm64` / `amd64`).

## Переменные окружения

| Переменная | По умолчанию | Описание |
| --- | --- | --- |
| `UI_ENABLE` | `1` | `1` — режим с Web UI (`nfqws2-ui` + `/etc/nfqws2/nfqws2.conf`); `0` — оригинальный режим без UI (`/opt/zapret2/config`) |
| `UI_PORT` | `8090` | Порт веб-интерфейса |
| `UI_AUTH` | `0` | `1` — включить вход по паролю `root` |
| `UI_PASSWORD` | — | Пароль пользователя `root` при `UI_AUTH=1` |

## Пример запуска на MikroTik

```mikrotik
/container add \
  name=nfqws2 \
  interface=NFQWS2 \
  remote-image="ghcr.io/m1c1b/nfqws2-mikrotik:latest" \
  root-dir=/usb1/docker/data/nfqws2 \
  mount=/usb1/docker/configs/nfqws2:/etc/nfqws2:rw \
  dns=1.1.1.1,8.8.8.8 \
  logging=yes \
  start-on-boot=yes

/container start [find name="nfqws2"]
```

После запуска веб-интерфейс доступен по адресу `http://<IP-контейнера>:8090/`.

Оригинальный репозиторий: [wiktorbgu/nfqws2-mikrotik](https://github.com/wiktorbgu/nfqws2-mikrotik)
