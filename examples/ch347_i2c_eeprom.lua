-- CH347 I2C EEPROM: scan, program, verify and read back a 24C02
--
-- Hardware: a CH347 USB bridge (I2C on SDA/SCL) wired to a 24C02 EEPROM with
-- A2/A1/A0 grounded, so the chip answers at 0x50. The script works with any
-- 24-series chip once EEPROM_GEOMETRY below matches it (see the EEPROM Lua API
-- docs for other chips).
--
-- On start the script:
--   1. scans the I2C bus and logs every device that answers,
--   2. programs a 16-byte test pattern into the LAST 16 bytes of the chip
--      (0xF0-0xFF) and verifies it by reading it back,
--   3. reads the test region again and logs it as hex.
-- Only the test region is overwritten; the rest of the chip is left as it was.
--
-- The message inputs repeat each step by hand (scan, program, read the test
-- region, dump the whole chip).

local EEPROM_GEOMETRY = { dev = 0x50, addr_bytes = 1, page = 8, chunk = 16 }
local TEST_ADDR = 0xF0
local TEST_LEN = 16

local chip

-- Bytes 0x00, 0x11, ..., 0xFF
local function test_pattern()
    local bytes = {}
    for i = 0, TEST_LEN - 1 do
        bytes[#bytes + 1] = i * 0x11
    end
    return bytes
end

local function to_hex(data)
    local hex = {}
    for i = 1, #data do
        hex[#hex + 1] = string.format("%02X", string.byte(data, i))
    end
    return table.concat(hex, " ")
end

function on_start()
    -- Helpers are registered after the script body runs, so create the chip here.
    chip = eeprom_new(EEPROM_GEOMETRY)

    i2c_scan(0x03, 0x77, 0)
    -- Requests on one connection run in order: the read sees the new data.
    chip:program(TEST_ADDR, test_pattern())
    chip:read(TEST_ADDR, TEST_LEN)
end

-- Log the addresses that ACKed in an i2c_scan result.
local function log_scan()
    local found = {}
    for addr = 1, #message.payload - 1 do
        if read_u8(message.payload, addr + 1) ~= 0 then
            found[#found + 1] = string.format("0x%02X", addr)
        end
    end
    if #found == 0 then
        log("warn", "I2C scan: no device answered, check wiring and pull-ups")
    else
        log("info", "I2C scan: devices at " .. table.concat(found, ", "))
    end
end

-- Log the final result of an EEPROM read / program / verify.
local function log_eeprom_complete()
    local phase = message:get_metadata("eeprom_phase")
    local result = message:get_value("result")
    if result == "mismatch" then
        log("error", string.format("EEPROM %s: mismatch at 0x%02X", phase, message:get_value("mismatch_at")))
    else
        log("info", string.format("EEPROM %s: %s", phase, result))
    end
end

function on_receive()
    if message:get_metadata("i2c_op") == "scan_response" then
        log_scan()
        return false
    end

    local op = message:get_metadata("eeprom_op")
    if op == "read_chunk" then
        local addr = message:get_metadata("eeprom_addr")
        log("info", string.format("EEPROM 0x%02X: %s", addr, to_hex(message.payload)))
        message.display_hex = true
        return true
    elseif op == "complete" then
        log_eeprom_complete()
    elseif op == "error" then
        log("error", "EEPROM " .. tostring(message:get_value("error")))
    end
    return false
end

--[[
{
  "version": "2.0.0",
  "name": "CH347 I2C EEPROM",
  "description": "Scan the I2C bus of a CH347 bridge, then program, verify and read back a 24C02 EEPROM",
  "configs": [
    {
      "app": {
        "app_transport": "ch347_transport",
        "app_codec": "timeout_codec",
        "app_transformer": "disable_transformer",
        "app_encoding": "UTF-8"
      },
      "ch347_transport": {
        "ch347_transport_i2c_speed": "1",
        "ch347_transport_spi_mode": "0",
        "ch347_transport_spi_clock": "1"
      }
    }
  ],
  "message_input_groups": [
    {
      "id": "28EEPR01",
      "name": "24C02 EEPROM",
      "inputs": [
        {
          "input_type": "i2c",
          "id": "28I2CSCN",
          "name": "Scan I2C bus",
          "op": "scan",
          "addr_start": 3,
          "addr_end": 119,
          "connection_id": 0
        },
        {
          "input_type": "eeprom",
          "id": "28EPROG1",
          "name": "Program test pattern (0xF0-0xFF)",
          "op": "program",
          "connection_id": 0,
          "preset": "24c02",
          "dev": 80,
          "addr": 240,
          "length": 16,
          "page": 8,
          "addr_bytes": 1,
          "chunk": 16,
          "write_ms": 5,
          "verify": true,
          "raw_value": "00 11 22 33 44 55 66 77 88 99 AA BB CC DD EE FF",
          "is_hex": true
        },
        {
          "input_type": "eeprom",
          "id": "28EREAD1",
          "name": "Read test region (0xF0-0xFF)",
          "op": "read",
          "connection_id": 0,
          "preset": "24c02",
          "dev": 80,
          "addr": 240,
          "length": 16,
          "page": 8,
          "addr_bytes": 1,
          "chunk": 16,
          "write_ms": 5,
          "verify": true,
          "raw_value": "",
          "is_hex": true
        },
        {
          "input_type": "eeprom",
          "id": "28EREAD2",
          "name": "Dump whole chip (256 B)",
          "op": "read",
          "connection_id": 0,
          "preset": "24c02",
          "dev": 80,
          "addr": 0,
          "length": 256,
          "page": 8,
          "addr_bytes": 1,
          "chunk": 16,
          "write_ms": 5,
          "verify": true,
          "raw_value": "",
          "is_hex": true
        }
      ]
    }
  ]
}
]]
