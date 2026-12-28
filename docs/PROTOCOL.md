# Protocol notes

How F75 Sync talks to the AULA F75 over Bluetooth. The command format comes from the OpenRGB community's work on the 2.4 GHz dongle ([issue 5166](https://gitlab.com/CalcProgrammer1/OpenRGB/-/issues/5166)). The Bluetooth details were checked on one F75.

## Device

| | |
|---|---|
| Vendor ID / product ID | `0x3554` / `0xFA07` |
| Vendor usage page | `0xFF02` |
| Report ID | `0x13`, output report |
| Packet size | 20 bytes, including the report ID |

## Packet

| Byte | Meaning |
|---|---|
| 0 | `0x13` |
| 1 | Command |
| 2 | Number of packets in this message |
| 3 | Index of this packet, from 0 |
| 4 | High half: mode. Low half: payload bytes used |
| 5-18 | Payload, padded with zeros |
| 19 | Sum of bytes 0-18, low 8 bits |

## Commands

**`0x05`: which model are you?** Payload is empty. In the reply, byte 10 is the model: `0xCD` for the F75.

**`0x88`: live color.** Temporary. The keyboard leaves this mode when the packets stop.

- Mode `0x20`, whole board: `R G B`
- Mode `0x10`, chosen keys: `R G B count key key ...`, repeated for each color. Long messages are split across packets every 14 bytes. Unlisted keys are expected to be off.

Example, all red:

```
13 88 01 00 23 ff 00 00 00 00 00 00 00 00 00 00 00 00 00 be
```

## Key numbers

`key = column * 6 + row`, counting from the top left. Esc is 0, `` ` `` is 1, Tab is 2, F1 is 12. The full list is in `Sources/Protocol.swift`.

## Speed

A write takes about 20 ms over Bluetooth (median of 67). A whole-board color needs one packet. Lighting all 81 mapped keys in one color needs seven.

## Over the cable

From OpenRGB's [merge request 3062](https://gitlab.com/CalcProgrammer1/OpenRGB/-/merge_requests/3062). Vendor ID `0x258A`, product ID `0x010C`. Everything uses feature report `0x06`, 520 bytes including the report ID, padded with zeros.

- **Model:** send `06 82 01 00 01 00 06`, then read feature report `0x06`. Byte 13 is the model, `0xCD` for the F75.
- **Live color:** send `06 08 00 00 01 00 7a 01`, then `R G B` for each key number from 0.
