(lang dune 3.21)
(name paragraph)
(generate_opam_files true)

(package
 (name paragraph)
 (synopsis "Local desktop task and reference workspace")
 (depends
  (ocaml (>= 5.4.0))
  core
  core_unix
  ppx_jane
  (ppx_expect :with-test)
  lablgtk3
  cairo2
  sqlite3))
