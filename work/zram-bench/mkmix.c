#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#define N 4096

int main(int argc, char **argv)
{
	int i, k, idx = 0;
	unsigned char ref[N], d[N];
	unsigned s = 0x13579bdfu;
	FILE *f = fopen(argv[1], "wb");

	if (!f) return 1;
	for (k = 0; k < 200; k++) {          /* similar page pairs */
		for (i = 0; i < N; i++) {
			s ^= s << 13; s ^= s >> 17; s ^= s << 5;
			ref[i] = (unsigned char)s;
		}
		memcpy(d, ref, N);
		for (i = 127; i < N; i += 251)
			d[i] ^= (unsigned char)(i | 1);
		fwrite(d, 1, N, f); idx++;
	}
	for (k = 0; k < 40; k++) {           /* exact duplicates */
		for (i = 0; i < N; i++)
			d[i] = (unsigned char)(k * 7 + i * 3);
		fwrite(d, 1, N, f); idx++;
	}
	for (k = 0; k < 86; k++) {           /* periodic */
		for (i = 0; i < N; i++)
			d[i] = (unsigned char)((i * 7u + i / 13u) % 29u);
		fwrite(d, 1, N, f); idx++;
	}
	fclose(f);
	fprintf(stderr, "pages=%d\n", idx);
	return 0;
}
