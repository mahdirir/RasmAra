// Minimal IEEE-754 binary32 -> binary16 conversion for generated HDR images.
// Kept in a header so V only needs one C function declaration.
#ifndef RASMARA_HALF_H
#define RASMARA_HALF_H

#include <stdint.h>
#include <string.h>

static inline uint16_t rasmara_f32_to_f16(float f) {
	uint32_t x = 0;
	memcpy(&x, &f, sizeof(x));
	uint32_t sign = (x >> 16) & 0x8000u;
	int32_t exp = (int32_t)((x >> 23) & 0xffu) - 127 + 15;
	uint32_t mant = x & 0x7fffffu;
	if (((x >> 23) & 0xffu) == 0) {
		return (uint16_t)sign; // zero / subnormal input
	}
	if (exp >= 31) {
		return (uint16_t)(sign | 0x7c00u); // overflow -> infinity
	}
	if (exp <= 0) {
		if (exp < -10) {
			return (uint16_t)sign;
		}
		mant |= 0x800000u;
		mant >>= (uint32_t)(14 - exp);
		return (uint16_t)(sign | (mant & 0x3ffu));
	}
	return (uint16_t)(sign | ((uint32_t)exp << 10) | (mant >> 13));
}

#endif // RASMARA_HALF_H
