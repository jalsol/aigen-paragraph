#include <caml/mlvalues.h>

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <shellapi.h>
#include <stdlib.h>

CAMLprim value paragraph_shell_open(value v_target)
{
  const char *utf8 = String_val(v_target);
  int utf8_len = (int)caml_string_length(v_target);
  if (utf8_len <= 0) {
    return Val_int(-1);
  }
  int wide_len = MultiByteToWideChar(CP_UTF8, 0, utf8, utf8_len, NULL, 0);
  if (wide_len <= 0) {
    return Val_int(-1);
  }
  wchar_t *wide = (wchar_t *)malloc(((size_t)wide_len + 1) * sizeof(wchar_t));
  if (wide == NULL) {
    return Val_int(-2);
  }
  int written = MultiByteToWideChar(CP_UTF8, 0, utf8, utf8_len, wide, wide_len);
  if (written <= 0) {
    free(wide);
    return Val_int(-1);
  }
  wide[written] = L'\0';
  INT_PTR res = (INT_PTR)ShellExecuteW(NULL, L"open", wide, NULL, NULL, SW_SHOWNORMAL);
  free(wide);
  return Val_int((int)res);
}
#else
CAMLprim value paragraph_shell_open(value v_target)
{
  (void)v_target;
  return Val_int(-3);
}
#endif
