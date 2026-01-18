#include <string.h>
#include <stdio.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "esp_log.h"
#include "esp_timer.h"

#include "nimble/nimble_port.h"
#include "nimble/nimble_port_freertos.h"
#include "host/ble_hs.h"
#include "host/util/util.h"
#include "services/gap/ble_svc_gap.h"
#include "services/gatt/ble_svc_gatt.h"

static const char *TAG = "BLE_EXAMPLE";

// --- UUID Definitions (16-bit) ---
#define ROBOT_SVC_UUID              0x00FF

#define CHR_PID1_UUID               0xFF01 // R/W: float[3] {kp, ki, kd}
#define CHR_PID2_UUID               0xFF02 // R/W: float[3]
#define CHR_PID3_UUID               0xFF03 // R/W: float[3]
#define CHR_PID4_UUID               0xFF04 // R/W: float[3]

#define CHR_VELOCITY_UUID           0xFF05 // R/W: float
#define CHR_YAW_ANGLE_UUID          0xFF06 // R/W: float
#define CHR_PITCH_AXIS_UUID         0xFF07 // R: float
#define CHR_PITCH_OFFSET_UUID       0xFF08 // R/W: float

#define CHR_ROBOT_HEIGHT_UUID       0xFF09 // R/W: float
#define CHR_LEFT_LEG_UUID           0xFF0A // R/W: float
#define CHR_RIGHT_LEG_UUID          0xFF0B // R/W: float

#define CHR_FALLEN_UUID             0xFF0C // Notify/Read: uint8_t
#define CHR_ACTION_UUID             0xFF0D // Write: uint8_t

typedef struct {
    float kp;
    float ki;
    float kd;
} pid_param_t;

static pid_param_t s_pid[4];
static float s_velocity = 0.0f;
static float s_yaw_angle = 0.0f;
static float s_pitch_axis = 0.0f;
static float s_pitch_offset = 0.0f;
static float s_robot_height = 0.0f;
static float s_left_leg = 0.0f;
static float s_right_leg = 0.0f;
static uint8_t s_fallen_status = 0;

static uint16_t s_fallen_val_handle;
static uint16_t s_conn_handle = BLE_HS_CONN_HANDLE_NONE;
static uint8_t s_addr_type;

static void ble_app_advertise(void);

static int float_arr_to_om(struct os_mbuf *om, const float *arr, int count) {
    return os_mbuf_append(om, arr, count * sizeof(float));
}

static int float_to_om(struct os_mbuf *om, float val) {
    return os_mbuf_append(om, &val, sizeof(float));
}

static int u8_to_om(struct os_mbuf *om, uint8_t val) {
    return os_mbuf_append(om, &val, sizeof(uint8_t));
}

static int gatt_svr_chr_access(uint16_t conn_handle, uint16_t attr_handle,
                               struct ble_gatt_access_ctxt *ctxt, void *arg) {
    uint16_t uuid = ble_uuid_u16(ctxt->chr->uuid);

    switch (uuid) {
        case CHR_PID1_UUID:
        case CHR_PID2_UUID:
        case CHR_PID3_UUID:
        case CHR_PID4_UUID: {
            int idx = uuid - CHR_PID1_UUID;
            if (ctxt->op == BLE_GATT_ACCESS_OP_READ_CHR) {
                ESP_LOGI(TAG, "READ PID%d", idx + 1);
                return float_arr_to_om(ctxt->om, (float *)&s_pid[idx], 3);
            } else if (ctxt->op == BLE_GATT_ACCESS_OP_WRITE_CHR) {
                if (ctxt->om->om_len != sizeof(pid_param_t)) return BLE_ATT_ERR_INVALID_ATTR_VALUE_LEN;
                os_mbuf_copydata(ctxt->om, 0, sizeof(pid_param_t), &s_pid[idx]);
                ESP_LOGI(TAG, "WRITE PID%d: P=%.4f I=%.4f D=%.4f", idx + 1, s_pid[idx].kp, s_pid[idx].ki, s_pid[idx].kd);
                return 0;
            }
            break;
        }

        case CHR_VELOCITY_UUID:
            if (ctxt->op == BLE_GATT_ACCESS_OP_READ_CHR) {
                ESP_LOGI(TAG, "READ VELOCITY");
                return float_to_om(ctxt->om, s_velocity);
            } else if (ctxt->op == BLE_GATT_ACCESS_OP_WRITE_CHR) {
                if (ctxt->om->om_len != sizeof(float)) return BLE_ATT_ERR_INVALID_ATTR_VALUE_LEN;
                os_mbuf_copydata(ctxt->om, 0, sizeof(float), &s_velocity);
                ESP_LOGI(TAG, "WRITE VELOCITY: %.4f", s_velocity);
                return 0;
            }
            break;

        case CHR_YAW_ANGLE_UUID:
            if (ctxt->op == BLE_GATT_ACCESS_OP_READ_CHR) {
                ESP_LOGI(TAG, "READ YAW");
                return float_to_om(ctxt->om, s_yaw_angle);
            } else if (ctxt->op == BLE_GATT_ACCESS_OP_WRITE_CHR) {
                if (ctxt->om->om_len != sizeof(float)) return BLE_ATT_ERR_INVALID_ATTR_VALUE_LEN;
                os_mbuf_copydata(ctxt->om, 0, sizeof(float), &s_yaw_angle);
                ESP_LOGI(TAG, "WRITE YAW: %.4f", s_yaw_angle);
                return 0;
            }
            break;

        case CHR_PITCH_AXIS_UUID:
            if (ctxt->op == BLE_GATT_ACCESS_OP_READ_CHR) {
                ESP_LOGI(TAG, "READ PITCH_AXIS");
                return float_to_om(ctxt->om, s_pitch_axis);
            }
            return BLE_ATT_ERR_WRITE_NOT_PERMITTED;

        case CHR_PITCH_OFFSET_UUID:
            if (ctxt->op == BLE_GATT_ACCESS_OP_READ_CHR) {
                ESP_LOGI(TAG, "READ PITCH_OFFSET");
                return float_to_om(ctxt->om, s_pitch_offset);
            } else if (ctxt->op == BLE_GATT_ACCESS_OP_WRITE_CHR) {
                if (ctxt->om->om_len != sizeof(float)) return BLE_ATT_ERR_INVALID_ATTR_VALUE_LEN;
                os_mbuf_copydata(ctxt->om, 0, sizeof(float), &s_pitch_offset);
                ESP_LOGI(TAG, "WRITE PITCH_OFFSET: %.4f", s_pitch_offset);
                return 0;
            }
            break;

        case CHR_ROBOT_HEIGHT_UUID:
            if (ctxt->op == BLE_GATT_ACCESS_OP_READ_CHR) {
                ESP_LOGI(TAG, "READ ROBOT_HEIGHT");
                return float_to_om(ctxt->om, s_robot_height);
            } else if (ctxt->op == BLE_GATT_ACCESS_OP_WRITE_CHR) {
                if (ctxt->om->om_len != sizeof(float)) return BLE_ATT_ERR_INVALID_ATTR_VALUE_LEN;
                os_mbuf_copydata(ctxt->om, 0, sizeof(float), &s_robot_height);
                ESP_LOGI(TAG, "WRITE ROBOT_HEIGHT: %.4f", s_robot_height);
                return 0;
            }
            break;

        case CHR_LEFT_LEG_UUID:
            if (ctxt->op == BLE_GATT_ACCESS_OP_READ_CHR) {
                ESP_LOGI(TAG, "READ LEFT_LEG");
                return float_to_om(ctxt->om, s_left_leg);
            } else if (ctxt->op == BLE_GATT_ACCESS_OP_WRITE_CHR) {
                if (ctxt->om->om_len != sizeof(float)) return BLE_ATT_ERR_INVALID_ATTR_VALUE_LEN;
                os_mbuf_copydata(ctxt->om, 0, sizeof(float), &s_left_leg);
                ESP_LOGI(TAG, "WRITE LEFT_LEG: %.4f", s_left_leg);
                return 0;
            }
            break;

        case CHR_RIGHT_LEG_UUID:
            if (ctxt->op == BLE_GATT_ACCESS_OP_READ_CHR) {
                ESP_LOGI(TAG, "READ RIGHT_LEG");
                return float_to_om(ctxt->om, s_right_leg);
            } else if (ctxt->op == BLE_GATT_ACCESS_OP_WRITE_CHR) {
                if (ctxt->om->om_len != sizeof(float)) return BLE_ATT_ERR_INVALID_ATTR_VALUE_LEN;
                os_mbuf_copydata(ctxt->om, 0, sizeof(float), &s_right_leg);
                ESP_LOGI(TAG, "WRITE RIGHT_LEG: %.4f", s_right_leg);
                return 0;
            }
            break;

        case CHR_FALLEN_UUID:
            if (ctxt->op == BLE_GATT_ACCESS_OP_READ_CHR) {
                ESP_LOGI(TAG, "READ FALLEN: %u", s_fallen_status);
                return u8_to_om(ctxt->om, s_fallen_status);
            }
            return BLE_ATT_ERR_WRITE_NOT_PERMITTED;

        case CHR_ACTION_UUID:
            if (ctxt->op == BLE_GATT_ACCESS_OP_WRITE_CHR) {
                if (ctxt->om->om_len != sizeof(uint8_t)) return BLE_ATT_ERR_INVALID_ATTR_VALUE_LEN;
                uint8_t action;
                os_mbuf_copydata(ctxt->om, 0, sizeof(uint8_t), &action);
                ESP_LOGI(TAG, "WRITE ACTION: %u", action);
                return 0;
            }
            return BLE_ATT_ERR_READ_NOT_PERMITTED;

        default:
            break;
    }

    return BLE_ATT_ERR_UNLIKELY;
}

static const struct ble_gatt_svc_def gatt_svr_svcs[] = {
    {
        .type = BLE_GATT_SVC_TYPE_PRIMARY,
        .uuid = BLE_UUID16_DECLARE(ROBOT_SVC_UUID),
        .characteristics = (struct ble_gatt_chr_def[]){
            { .uuid = BLE_UUID16_DECLARE(CHR_PID1_UUID), .access_cb = gatt_svr_chr_access, .flags = BLE_GATT_CHR_F_READ | BLE_GATT_CHR_F_WRITE },
            { .uuid = BLE_UUID16_DECLARE(CHR_PID2_UUID), .access_cb = gatt_svr_chr_access, .flags = BLE_GATT_CHR_F_READ | BLE_GATT_CHR_F_WRITE },
            { .uuid = BLE_UUID16_DECLARE(CHR_PID3_UUID), .access_cb = gatt_svr_chr_access, .flags = BLE_GATT_CHR_F_READ | BLE_GATT_CHR_F_WRITE },
            { .uuid = BLE_UUID16_DECLARE(CHR_PID4_UUID), .access_cb = gatt_svr_chr_access, .flags = BLE_GATT_CHR_F_READ | BLE_GATT_CHR_F_WRITE },
            { .uuid = BLE_UUID16_DECLARE(CHR_VELOCITY_UUID), .access_cb = gatt_svr_chr_access, .flags = BLE_GATT_CHR_F_READ | BLE_GATT_CHR_F_WRITE },
            { .uuid = BLE_UUID16_DECLARE(CHR_YAW_ANGLE_UUID), .access_cb = gatt_svr_chr_access, .flags = BLE_GATT_CHR_F_READ | BLE_GATT_CHR_F_WRITE },
            { .uuid = BLE_UUID16_DECLARE(CHR_PITCH_AXIS_UUID), .access_cb = gatt_svr_chr_access, .flags = BLE_GATT_CHR_F_READ },
            { .uuid = BLE_UUID16_DECLARE(CHR_PITCH_OFFSET_UUID), .access_cb = gatt_svr_chr_access, .flags = BLE_GATT_CHR_F_READ | BLE_GATT_CHR_F_WRITE },
            { .uuid = BLE_UUID16_DECLARE(CHR_ROBOT_HEIGHT_UUID), .access_cb = gatt_svr_chr_access, .flags = BLE_GATT_CHR_F_READ | BLE_GATT_CHR_F_WRITE },
            { .uuid = BLE_UUID16_DECLARE(CHR_LEFT_LEG_UUID), .access_cb = gatt_svr_chr_access, .flags = BLE_GATT_CHR_F_READ | BLE_GATT_CHR_F_WRITE },
            { .uuid = BLE_UUID16_DECLARE(CHR_RIGHT_LEG_UUID), .access_cb = gatt_svr_chr_access, .flags = BLE_GATT_CHR_F_READ | BLE_GATT_CHR_F_WRITE },
            { .uuid = BLE_UUID16_DECLARE(CHR_FALLEN_UUID), .access_cb = gatt_svr_chr_access, .flags = BLE_GATT_CHR_F_READ | BLE_GATT_CHR_F_NOTIFY, .val_handle = &s_fallen_val_handle },
            { .uuid = BLE_UUID16_DECLARE(CHR_ACTION_UUID), .access_cb = gatt_svr_chr_access, .flags = BLE_GATT_CHR_F_WRITE },
            { 0 }
        },
    },
    { 0 },
};

static void fallen_timer_cb(void *arg) {
    if (s_conn_handle == BLE_HS_CONN_HANDLE_NONE) return;
    s_fallen_status = !s_fallen_status;
    ble_gatts_notify(s_conn_handle, s_fallen_val_handle);
    ESP_LOGI(TAG, "NOTIFY FALLEN: %u", s_fallen_status);
}

static int ble_gap_event(struct ble_gap_event *event, void *arg) {
    switch (event->type) {
        case BLE_GAP_EVENT_CONNECT:
            ESP_LOGI(TAG, "CONNECT status=%d", event->connect.status);
            if (event->connect.status == 0) {
                s_conn_handle = event->connect.conn_handle;
            } else {
                ble_app_advertise();
            }
            break;

        case BLE_GAP_EVENT_DISCONNECT:
            ESP_LOGI(TAG, "DISCONNECT reason=0x%04x", event->disconnect.reason);
            s_conn_handle = BLE_HS_CONN_HANDLE_NONE;
            ble_app_advertise();
            break;

        case BLE_GAP_EVENT_SUBSCRIBE:
            ESP_LOGI(TAG, "SUBSCRIBE attr=%d notify=%d", event->subscribe.attr_handle, event->subscribe.cur_notify);
            break;

        default:
            break;
    }
    return 0;
}

static void ble_app_advertise(void) {
    struct ble_hs_adv_fields fields = {0};

    const char *name = "MIPIRobot";
    fields.name = (uint8_t *)name;
    fields.name_len = strlen(name);
    fields.name_is_complete = 1;

    fields.flags = BLE_HS_ADV_F_DISC_GEN | BLE_HS_ADV_F_BREDR_UNSUP;

    fields.uuids16 = (ble_uuid16_t[]){ BLE_UUID16_INIT(ROBOT_SVC_UUID) };
    fields.num_uuids16 = 1;
    fields.uuids16_is_complete = 1;

    int rc = ble_gap_adv_set_fields(&fields);
    if (rc != 0) {
        ESP_LOGE(TAG, "adv_set_fields rc=%d", rc);
        return;
    }

    struct ble_gap_adv_params adv_params = {0};
    adv_params.conn_mode = BLE_GAP_CONN_MODE_UND;
    adv_params.disc_mode = BLE_GAP_DISC_MODE_GEN;

    rc = ble_gap_adv_start(s_addr_type, NULL, BLE_HS_FOREVER, &adv_params, ble_gap_event, NULL);
    if (rc != 0) {
        ESP_LOGE(TAG, "adv_start rc=%d", rc);
        return;
    }

    ESP_LOGI(TAG, "Advertising as %s", name);
}

static void ble_app_on_sync(void) {
    int rc = ble_hs_id_infer_auto(0, &s_addr_type);
    if (rc != 0) {
        ESP_LOGE(TAG, "id_infer_auto rc=%d", rc);
        return;
    }
    ble_app_advertise();
}

static void ble_app_on_reset(int reason) {
    ESP_LOGW(TAG, "reset reason=%d", reason);
}

static void ble_host_task(void *param) {
    nimble_port_run();
    nimble_port_freertos_deinit();
}

void app_main(void) {
    ESP_LOGI(TAG, "Starting BLE example");

    nimble_port_init();

    ble_hs_cfg.sync_cb = ble_app_on_sync;
    ble_hs_cfg.reset_cb = ble_app_on_reset;

    ble_svc_gap_init();
    ble_svc_gatt_init();

    ble_gatts_count_cfg(gatt_svr_svcs);
    ble_gatts_add_svcs(gatt_svr_svcs);

    ble_svc_gap_device_name_set("MIPIRobot");

    esp_timer_handle_t timer;
    const esp_timer_create_args_t tcfg = {
        .callback = fallen_timer_cb,
        .name = "fallen_notify"
    };
    esp_timer_create(&tcfg, &timer);
    esp_timer_start_periodic(timer, 1000 * 1000);

    nimble_port_freertos_init(ble_host_task);

    ESP_LOGI(TAG, "BLE example ready");
}
