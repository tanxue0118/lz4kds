#ifndef _SYNTH_PRELUDE_H
#define _SYNTH_PRELUDE_H

/* Minimal stand-in for the kernel environment, only for syntax checking. */

#include <stdbool.h>
#include <stddef.h>
#include <string.h>
#include <errno.h>
#undef EOPNOTSUPP
#define EOPNOTSUPP ENOTSUP

typedef unsigned char u8;
typedef unsigned int u32;
typedef unsigned long ulong;
typedef int s32;

#define PAGE_SIZE	4096UL
#define PAGE_SHIFT	12
#undef INT_MIN
#define INT_MIN		(-2147483647 - 1)

#define IS_ENABLED(x)	1

#define ARRAY_SIZE(a)	(sizeof(a) / sizeof((a)[0]))

struct hlist_node {
	struct hlist_node *next, **pprev;
};

#define hlist_entry(ptr, type, member) \
	((type *)((char *)(ptr) - offsetof(type, member)))

typedef struct {
	int v;
} local_lock_t;

struct __percpu_marker { int x; };

#define __percpu

void local_lock(local_lock_t *l);
void local_unlock(local_lock_t *l);
void local_lock_init(local_lock_t *l);

void *alloc_percpu_dummy(size_t sz);
#define alloc_percpu(t)		((t __percpu *)alloc_percpu_dummy(sizeof(t)))
#define per_cpu_ptr(p, cpu)	((void)(cpu), (p))
#define this_cpu_ptr(p)		(p)

void free_percpu(const void *p);

bool sysfs_streq(const char *a, const char *b);
int scnprintf(char *buf, size_t size, const char *fmt, ...);
void *vzalloc(unsigned long sz);
void vfree(const void *p);
void *kzalloc(size_t sz, int flags);
void kfree(const void *p);
#define GFP_KERNEL	0

#define ERR_PTR(e)	((void *)(long)(e))
#define IS_ERR(p)	0
#define PTR_ERR(p)	((long)(p))

#define CPUHP_ZCOMP_PREPARE	0
int cpuhp_state_add_instance(int state, struct hlist_node *node);
int cpuhp_state_remove_instance(int state, struct hlist_node *node);

#define BUILD_BUG_ON(x)		do { } while (0)
#define pr_err(fmt, ...)	do { } while (0)

#endif




