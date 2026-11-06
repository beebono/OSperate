#include <dirent.h>
#include <fcntl.h>
#include <linux/input.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

static int find(const char *want)
{
	DIR *d = opendir("/dev/input");
	struct dirent *e;
	char path[300], name[256];
	int fd;

	if (!d)
		return -1;
	while ((e = readdir(d))) {
		if (strncmp(e->d_name, "event", 5))
			continue;
		snprintf(path, sizeof(path), "/dev/input/%s", e->d_name);
		fd = open(path, O_RDONLY);
		if (fd < 0)
			continue;
		if (ioctl(fd, EVIOCGNAME(sizeof(name)), name) > 0 && !strcmp(name, want)) {
			closedir(d);
			return fd;
		}
		close(fd);
	}
	closedir(d);
	return -1;
}

static void say(int in)
{
	puts(in ? "hp" : "speaker");
	fflush(stdout);
}

int main(int argc, char **argv)
{
	const char *want = argc > 1 ? argv[1] : "rk817_hp Headphones";
	unsigned char sw[(SW_MAX + 8) / 8] = { 0 };
	struct input_event ev;
	int fd = find(want);
	int state;

	if (fd < 0)
		return 1;
	ioctl(fd, EVIOCGSW(sizeof(sw)), sw);
	state = !!(sw[SW_HEADPHONE_INSERT / 8] & (1 << (SW_HEADPHONE_INSERT % 8)));
	say(state);
	while (read(fd, &ev, sizeof(ev)) == sizeof(ev)) {
		if (ev.type == EV_SW && ev.code == SW_HEADPHONE_INSERT && !!ev.value != state) {
			state = !!ev.value;
			say(state);
		}
	}
	return 0;
}
