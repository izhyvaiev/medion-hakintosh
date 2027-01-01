#pragma once
extern int fake_argc; extern char **fake_argv;
#define _NSGetArgc() (&fake_argc)
#define _NSGetArgv() (&fake_argv)
