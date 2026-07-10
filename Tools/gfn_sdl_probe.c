#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

typedef struct {
  uint8_t data[16];
} SDL_JoystickGUID;

int main(void) {
  const char *framework =
      "/Applications/GeForceNOW.app/Contents/Frameworks/SDL2.framework/SDL2";
  void *library = dlopen(framework, RTLD_NOW | RTLD_LOCAL);
  if (!library) {
    fprintf(stderr, "Unable to load GeForce NOW SDL2: %s\n", dlerror());
    return 1;
  }

#define LOAD(name)                                                              \
  __typeof__(name) *name##_fn = (__typeof__(name) *)dlsym(library, #name);      \
  if (!name##_fn) {                                                             \
    fprintf(stderr, "Missing SDL symbol: %s\n", #name);                       \
    return 2;                                                                   \
  }

  int SDL_Init(uint32_t);
  int SDL_NumJoysticks(void);
  const char *SDL_JoystickNameForIndex(int);
  SDL_JoystickGUID SDL_JoystickGetDeviceGUID(int);
  void SDL_JoystickGetGUIDString(SDL_JoystickGUID, char *, int);
  int SDL_IsGameController(int);
  char *SDL_GameControllerMappingForDeviceIndex(int);
  void SDL_free(void *);
  void SDL_Quit(void);

  LOAD(SDL_Init)
  LOAD(SDL_NumJoysticks)
  LOAD(SDL_JoystickNameForIndex)
  LOAD(SDL_JoystickGetDeviceGUID)
  LOAD(SDL_JoystickGetGUIDString)
  LOAD(SDL_IsGameController)
  LOAD(SDL_GameControllerMappingForDeviceIndex)
  LOAD(SDL_free)
  LOAD(SDL_Quit)

  if (SDL_Init_fn(0x00000200u) != 0) {
    fprintf(stderr, "SDL joystick initialization failed.\n");
    return 3;
  }

  int count = SDL_NumJoysticks_fn();
  printf("GeForce NOW SDL sees %d joystick(s).\n", count);
  for (int index = 0; index < count; index++) {
    char guid[33] = {0};
    SDL_JoystickGUID value = SDL_JoystickGetDeviceGUID_fn(index);
    SDL_JoystickGetGUIDString_fn(value, guid, sizeof(guid));
    int recognized = SDL_IsGameController_fn(index);
    printf("[%d] %s\n    GUID: %s\n    recognized game controller: %s\n", index,
           SDL_JoystickNameForIndex_fn(index), guid,
           recognized ? "yes" : "no");
    if (recognized) {
      char *mapping = SDL_GameControllerMappingForDeviceIndex_fn(index);
      if (mapping) {
        printf("    mapping: %s\n", mapping);
        SDL_free_fn(mapping);
      }
    }
  }

  SDL_Quit_fn();
  dlclose(library);
  return 0;
}
