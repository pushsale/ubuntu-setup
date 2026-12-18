// Khai báo các hàm IOHIDEventSystem riêng của IOKit (có export nhưng không có header công khai), dùng để đọc
// nhiệt độ trên Apple Silicon mà không cần quyền root. Cùng cách các app như Stats, macmon đang dùng.
#include <CoreFoundation/CoreFoundation.h>
#include <stdint.h>

typedef CFTypeRef IOHIDEventSystemClientRef;
typedef CFTypeRef IOHIDServiceClientRef;
typedef CFTypeRef IOHIDEventRef;  // khai báo là CFTypeRef để Swift tự quản lý bộ nhớ theo quy tắc Create/Copy

CF_IMPLICIT_BRIDGING_ENABLED
IOHIDEventSystemClientRef IOHIDEventSystemClientCreate(CFAllocatorRef allocator);
int IOHIDEventSystemClientSetMatching(IOHIDEventSystemClientRef client, CFDictionaryRef match);
CFArrayRef IOHIDEventSystemClientCopyServices(IOHIDEventSystemClientRef client);
CFTypeRef IOHIDServiceClientCopyProperty(IOHIDServiceClientRef service, CFStringRef key);
IOHIDEventRef IOHIDServiceClientCopyEvent(IOHIDServiceClientRef service, int64_t type, int32_t options, int64_t timestamp);
double IOHIDEventGetFloatValue(IOHIDEventRef event, int32_t field);
CF_IMPLICIT_BRIDGING_DISABLED

#define HUD_IOHID_EVENT_TYPE_TEMPERATURE 15
#define HUD_IOHID_TEMPERATURE_FIELD (15 << 16)

// AppleSMC: đọc tốc độ quạt (F0Ac, F0Mx). Bố cục struct theo giao diện người dùng của driver AppleSMC.
typedef struct { char major, minor, build, reserved[1]; uint16_t release; } HudSMCVers;
typedef struct { uint16_t version, length; uint32_t cpuPLimit, gpuPLimit, memPLimit; } HudSMCPLimit;
typedef struct { uint32_t dataSize, dataType; char dataAttributes; } HudSMCKeyInfo;
typedef struct {
    uint32_t key;
    HudSMCVers vers;
    HudSMCPLimit pLimitData;
    HudSMCKeyInfo keyInfo;
    char result, status, data8;
    uint32_t data32;
    unsigned char bytes[32];
} HudSMCKeyData;
