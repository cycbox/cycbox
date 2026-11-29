-- Modbus TCP Loopback Demo (no hardware needed)
-- A simulated Modbus TCP device and a client polling it, both on this computer.
-- Uses Premium components (TCP Server transport, Modbus TCP codecs); a trial account is enough.
--
-- Connection 0 is the device: a TCP server on 127.0.0.1:1502 with the Modbus TCP Server codec. Its data store
-- moves on its own through the codec's built-in effects:
--   input register 0: temperature x10 (sine around 23.5 °C plus noise)
--   input register 1: humidity x10 (random walk between 40 and 70 %)
--   input register 2: pressure in hPa x10 (slow sine around 1013 hPa)
--   input register 3: uptime counter (+1 per second)
--   discrete input 0: toggles every 2 s; holding register 0: a setpoint the client can write
--
-- Connection 1 is the client: a TCP client to 127.0.0.1:1502 with the Modbus TCP codec. This script polls the
-- input registers once a second and turns the raw registers into named, scaled values for the dashboard. The
-- codec already decodes every response (modbus_tcp_1:30001 ...); the script only adds friendlier names.

local CLIENT = 1 -- connection 0 is the simulated device
local POLL_MS = 1000

local last_poll = 0
local polls = 0

function on_start()
  log("info", "Loopback demo: polling the simulated device on 127.0.0.1:1502 every second")
end

function on_timer(timestamp_ms)
  if timestamp_ms - last_poll < POLL_MS then
    return
  end
  last_poll = timestamp_ms
  -- Input registers 0-3 of the simulated device, sent on the client connection.
  modbus_tcp_read_input_registers(0, 4, 0, CLIENT)
end

function on_receive()
  if message.connection_id ~= CLIENT then
    return false
  end
  local temperature = message:get_value("modbus_tcp_1:30001")
  if temperature == nil then
    return false
  end
  local humidity = message:get_value("modbus_tcp_1:30002")
  local pressure = message:get_value("modbus_tcp_1:30003")
  local uptime = message:get_value("modbus_tcp_1:30004")

  message:add_float_value("temperature", temperature / 10)
  message:add_float_value("humidity", humidity / 10)
  message:add_float_value("pressure", pressure / 10)
  message:add_int_value("uptime", uptime)

  polls = polls + 1
  if polls % 10 == 0 then
    log("info", string.format("T=%.1f °C  RH=%.1f %%  P=%.1f hPa  uptime=%d s",
      temperature / 10, humidity / 10, pressure / 10, uptime))
  end
  return true
end

--[[
{
  "version": "2.0.0",
  "name": "Modbus TCP Loopback Demo",
  "description": "A simulated Modbus TCP device and a client polling it on localhost: live terminal, values and charts without hardware.",
  "configs": [
    {
      "app": {
        "app_transport": "tcp_server_transport",
        "app_codec": "modbus_tcp_server_codec",
        "app_transformer": "disable_transformer",
        "app_encoding": "UTF-8"
      },
      "tcp_server_transport": {
        "tcp_server_transport_bind_address": "127.0.0.1",
        "tcp_server_transport_bind_port": 1502
      },
      "modbus_tcp_server_codec": {
        "modbus_tcp_server_codec_unit_id": 1,
        "modbus_tcp_server_codec_initial_state": "{\n  \"coils\": {\"0\": false, \"1\": false},\n  \"discrete_inputs\": {\"0\": false, \"1\": true},\n  \"holding_registers\": {\"0\": 250, \"1\": 600},\n  \"input_registers\": {\"0\": 235, \"1\": 550, \"2\": 10132, \"3\": 0},\n  \"effects\": [\n    {\"type\": \"sine\", \"target\": \"input_registers\", \"address\": 0, \"amplitude\": 25, \"period_ms\": 60000},\n    {\"type\": \"noise\", \"target\": \"input_registers\", \"address\": 0, \"amplitude\": 2},\n    {\"type\": \"random_walk\", \"target\": \"input_registers\", \"address\": 1, \"step\": 3, \"interval_ms\": 1000, \"min\": 400, \"max\": 700},\n    {\"type\": \"sine\", \"target\": \"input_registers\", \"address\": 2, \"amplitude\": 15, \"period_ms\": 180000},\n    {\"type\": \"ramp\", \"target\": \"input_registers\", \"address\": 3, \"step\": 1, \"interval_ms\": 1000, \"min\": 0, \"max\": 65535, \"wrap\": true},\n    {\"type\": \"toggle\", \"target\": \"discrete_inputs\", \"address\": 0, \"period_ms\": 2000}\n  ]\n}"
      }
    },
    {
      "app": {
        "app_transport": "tcp_client_transport",
        "app_codec": "modbus_tcp_codec",
        "app_transformer": "disable_transformer",
        "app_encoding": "UTF-8"
      },
      "tcp_client_transport": {
        "tcp_client_transport_host": "127.0.0.1",
        "tcp_client_transport_port": 1502
      },
      "modbus_tcp_codec": {
        "unit_id": 1
      }
    }
  ],
  "message_input_groups": [
    {
      "id": "LBDEMO01",
      "name": "Simulated Device",
      "inputs": [
        {
          "input_type": "modbus_tcp",
          "id": "LBREADIR",
          "name": "Read Sensors (IR 0-3)",
          "function_code": "read_input_registers",
          "start_address": 0,
          "quantity": 4,
          "data_value": "",
          "connection_id": 1
        },
        {
          "input_type": "modbus_tcp",
          "id": "LBREADDI",
          "name": "Read Status Inputs (DI 0-1)",
          "function_code": "read_discrete_inputs",
          "start_address": 0,
          "quantity": 2,
          "data_value": "",
          "connection_id": 1
        },
        {
          "input_type": "modbus_tcp",
          "id": "LBREADHR",
          "name": "Read Setpoints (HR 0-1)",
          "function_code": "read_holding_registers",
          "start_address": 0,
          "quantity": 2,
          "data_value": "",
          "connection_id": 1
        },
        {
          "input_type": "modbus_tcp",
          "id": "LBWRITHR",
          "name": "Set Temperature Setpoint to 26.0 °C (HR 0)",
          "function_code": "write_single_register",
          "start_address": 0,
          "quantity": 0,
          "data_value": "0104",
          "connection_id": 1
        }
      ]
    }
  ],
  "dashboards": [
    {
      "widgets": [
        {
          "id": "LBTEMPCH",
          "name": "Temperature and Humidity",
          "widget_type": "lineChart",
          "colspan": 4,
          "rowspan": 3,
          "lines": [
            {
              "data_value_id": "temperature",
              "label": "Temperature",
              "color": 4293874512,
              "width": 2,
              "dash_pattern": "solid",
              "unit": "°C"
            },
            {
              "data_value_id": "humidity",
              "label": "Humidity",
              "color": 4282557941,
              "width": 2,
              "dash_pattern": "solid",
              "unit": "%"
            }
          ]
        },
        {
          "id": "LBPRESSG",
          "name": "Pressure",
          "widget_type": "radialGauge",
          "colspan": 2,
          "rowspan": 2,
          "data_value_id": "pressure",
          "min": 980,
          "max": 1040,
          "decimal_places": 1,
          "unit": "hPa"
        },
        {
          "id": "LBVALUES",
          "name": "Simulated Device",
          "widget_type": "valueCard",
          "colspan": 2,
          "rowspan": 1,
          "items": [
            {"data_value_id": "temperature", "label": "Temperature", "unit": "°C", "decimal_places": 1},
            {"data_value_id": "humidity", "label": "Humidity", "unit": "%", "decimal_places": 1},
            {"data_value_id": "uptime", "label": "Uptime", "unit": "s", "decimal_places": 0}
          ]
        }
      ]
    }
  ]
}
]]
