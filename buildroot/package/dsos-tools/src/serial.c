#include <stdint.h>
#include <stdio.h>

static uint32_t crc32_raw(uint32_t crc, const uint8_t *p, int n)
{
	while (n--) {
		crc ^= *p++;
		for (int k = 0; k < 8; k++)
			crc = (crc >> 1) ^ (0xedb88320u & -(crc & 1));
	}
	return crc;
}

int main(int argc, char **argv)
{
	const char *path = argc > 1 ? argv[1] : "/sys/bus/nvmem/devices/rockchip-otp0/nvmem";
	uint8_t id[16], lo[8], hi[8];
	FILE *f = fopen(path, "rb");

	if (!f || fseek(f, 0x0a, SEEK_SET) || fread(id, 1, sizeof(id), f) != sizeof(id))
		return 1;
	fclose(f);
	for (int i = 0; i < 8; i++) {
		lo[i] = id[2 * i + 1];
		hi[i] = id[2 * i];
	}
	uint32_t a = crc32_raw(0, lo, 8);
	uint32_t b = crc32_raw(a, hi, 8);
	printf("%08x%08x\n", b, a);
	return 0;
}
