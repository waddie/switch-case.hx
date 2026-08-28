;;; test-switch-case-core.scm — unit tests for switch-case-core.scm
;;;
;;; Run in file mode: steel tests/test-switch-case-core.scm

(require "steel-test/test.scm")
(require "../switch-case-core.scm")

;; One row of the conversion table: every re-tokenising and recasing style
;; applied to the same input.
(define (row input snake kebab constant camel pascal title sentence)
  (testing input
    (is (= snake (to-snake-case input)) "snake")
    (is (= kebab (to-kebab-case input)) "kebab")
    (is (= constant (to-constant-case input)) "constant")
    (is (= camel (to-camel-case input)) "camel")
    (is (= pascal (to-pascal-case input)) "pascal")
    (is (= title (to-title-case input)) "title")
    (is (= sentence (to-sentence-case input)) "sentence")))

(deftest conversion-table
  ;;   input          snake  kebab  constant  camel  pascal  title  sentence
  (row "my_variable_name"
    "my_variable_name"
    "my-variable-name"
    "MY_VARIABLE_NAME"
    "myVariableName"
    "MyVariableName"
    "My Variable Name"
    "My variable name")
  (row "kebab-case-thing"
    "kebab_case_thing"
    "kebab-case-thing"
    "KEBAB_CASE_THING"
    "kebabCaseThing"
    "KebabCaseThing"
    "Kebab Case Thing"
    "Kebab case thing")
  (row "MY_CONST_VALUE"
    "my_const_value"
    "my-const-value"
    "MY_CONST_VALUE"
    "myConstValue"
    "MyConstValue"
    "My Const Value"
    "My const value")
  (row "hello world"
    "hello_world"
    "hello-world"
    "HELLO_WORLD"
    "helloWorld"
    "HelloWorld"
    "Hello World"
    "Hello world")
  (row "a" "a" "a" "A" "a" "A" "A" "A")
  (row "" "" "" "" "" "" "" ""))

(deftest acronyms-split-before-their-last-letter
  ;; The capital that starts the next word is the one followed by a lower-case
  ;; character, so HTTPServer is HTTP + Server, not HTTPS + erver.
  (row "HTTPServer"
    "http_server"
    "http-server"
    "HTTP_SERVER"
    "httpServer"
    "HttpServer"
    "Http Server"
    "Http server")
  (row "parseURL"
    "parse_url"
    "parse-url"
    "PARSE_URL"
    "parseUrl"
    "ParseUrl"
    "Parse Url"
    "Parse url")
  ;; A run of capitals with nothing after it is a single word.
  (row "URL" "url" "url" "URL" "url" "Url" "Url" "Url")
  ;; A digit is not upper-case, so the capital after one starts a word.
  (row "parse2Json"
    "parse2_json"
    "parse2-json"
    "PARSE2_JSON"
    "parse2Json"
    "Parse2Json"
    "Parse2 Json"
    "Parse2 json"))

(deftest apostrophes-hold-a-word-together
  (row "user's name"
    "users_name"
    "users-name"
    "USERS_NAME"
    "usersName"
    "UsersName"
    "User's Name"
    "User's name")
  (row "don't stop"
    "dont_stop"
    "dont-stop"
    "DONT_STOP"
    "dontStop"
    "DontStop"
    "Don't Stop"
    "Don't stop")
  (testing "the typographic apostrophe counts too"
    (is (= "dont_stop" (to-snake-case "don’t stop")))
    (is (= "Don’t Stop" (to-title-case "don’t stop")))))

(deftest punctuation-breaks-words-but-survives-recasing
  ;; The re-tokenising styles pull the words out and drop what was between
  ;; them; Title and Sentence case leave the punctuation where it was.
  (row "foo.bar"
    "foo_bar"
    "foo-bar"
    "FOO_BAR"
    "fooBar"
    "FooBar"
    "Foo.Bar"
    "Foo.bar")
  (row "path/to/file"
    "path_to_file"
    "path-to-file"
    "PATH_TO_FILE"
    "pathToFile"
    "PathToFile"
    "Path/To/File"
    "Path/to/file")
  (row "hello,  world!"
    "hello_world"
    "hello-world"
    "HELLO_WORLD"
    "helloWorld"
    "HelloWorld"
    "Hello,  World!"
    "Hello,  world!"))

(deftest indentation-and-padding-are-left-alone
  (row "  padded_word  "
    "  padded_word  "
    "  padded-word  "
    "  PADDED_WORD  "
    "  paddedWord  "
    "  PaddedWord  "
    "  Padded Word  "
    "  Padded word  ")
  (row "   " "   " "   " "   " "   " "   " "   " "   ")
  (testing "a tab is padding like any other whitespace"
    (is (= "\tfoo_bar" (to-snake-case "\tfooBar")))
    (is (= "\tFoo Bar" (to-title-case "\tfooBar")))))

(deftest each-line-is-converted-on-its-own
  (testing "indentation survives"
    (is (= "  foo\n    bar_baz\n" (to-snake-case "  foo\n    barBaz\n")))
    (is (= "  Foo\n    Bar Baz\n" (to-title-case "  foo\n    barBaz\n"))))
  (testing "a CRLF ending is trailing whitespace, so it survives"
    (is (= "foo_bar\r\nbaz_qux" (to-snake-case "fooBar\r\nbazQux")))
    (is (= "Foo Bar\r\nBaz Qux" (to-title-case "fooBar\r\nbazQux"))))
  (testing "blank lines are kept"
    (is (= "A\n\nB" (to-title-case "a\n\nb")))
    (is (= "a\n\nb" (to-snake-case "a\n\nb"))))
  (testing "sentence case capitalises the first word of every line"
    (is (= "Foo bar\nBaz qux" (to-sentence-case "fooBar\nbazQux")))))

(deftest title-and-sentence-case-retokenise-only-without-whitespace
  (testing "no whitespace in the line, so the words gain spaces"
    (is (= "Hello World" (to-title-case "helloWorld")))
    (is (= "Hello world" (to-sentence-case "helloWorld")))
    (is (= "Foo Bar Baz" (to-title-case "foo--bar__baz"))))
  (testing "whitespace already present, so the layout is kept"
    (is (= "Set MyVar = 1" (to-title-case "set myVar = 1")))
    (is (= "The HttpServer Thing" (to-title-case "the HTTPServer thing")))
    (is (= "Two  Spaces" (to-title-case "two  spaces")))))

(deftest the-letter-case-styles-change-nothing-else
  (testing "uppercase"
    (is (= "HELLO, WORLD!\r\n  BYE" (to-uppercase "Hello, world!\r\n  bye"))))
  (testing "lowercase"
    (is (= "hello, world!\r\n  bye" (to-lowercase "Hello, World!\r\n  BYE"))))
  (testing "alternate case flips each cased character"
    (is (= "hELLO, wORLD!" (to-alternate-case "Hello, World!")))
    (is (= "Hello, World!" (to-alternate-case (to-alternate-case "Hello, World!"))))))

(deftest converting-twice-is-converting-once
  (define corpus
    (list "my_variable_name" "HTTPServer" "parse2Json" "user's name"
      "hello,  world!"
      "  padded_word  "
      "path/to/file"
      "   "
      ""
      "  foo\n    barBaz\n"
      "fooBar\r\nbazQux"))
  (define styles
    (list (cons "snake" to-snake-case)
      (cons "kebab" to-kebab-case)
      (cons "constant" to-constant-case)
      (cons "camel" to-camel-case)
      (cons "pascal" to-pascal-case)
      (cons "title" to-title-case)
      (cons "sentence" to-sentence-case)
      (cons "uppercase" to-uppercase)
      (cons "lowercase" to-lowercase)))
  (for-each
    (lambda (style)
      (for-each
        (lambda (input)
          (define once ((cdr style) input))
          (is (= once ((cdr style) once)) (string-append (car style) " " input)))
        corpus))
    styles))

(run-tests!)
