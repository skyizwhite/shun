# shun

On-demand revalidation for Common Lisp web apps, in the spirit of Next.js's `revalidateTag` and `revalidatePath`. Named after 旬, the season when food is at its freshest.

A page is rendered once, served with `stale-while-revalidate`, and only rendered again after the data behind it changes. Three pieces make that work:

- **Tagged fetchers**: `deffetcher` memoizes a data fetch and files it under tags. `revalidate-tag` drops every cached result under a tag.
- **Path versions**: `revalidate-path` bumps a counter for one path. `page-version` reads it.
- **`*mw-shun*`**: a [Lack](https://github.com/fukamachi/lack) middleware that stamps each page with a weak ETag made of the build id and the path's version, and answers a matching `If-None-Match` with `304` before the app runs.

Every piece keeps its state in memory, so it fits a single-process deployment. Data caches and path versions are synchronized on SBCL only.

## Usage

```lisp
(defpackage #:app/main
  (:use #:cl)
  (:import-from #:lack)
  (:import-from #:shun
                #:deffetcher
                #:revalidate-tag
                #:revalidate-path
                #:*mw-shun*
                #:*swr-cache-control*))
(in-package #:app/main)

(deffetcher fetch-post (id) ("post")
  (cms:get-post id))

(deffetcher fetch-post-list () ("post")
  (cms:list-posts))

(defparameter *app*
  (lack:builder
   *mw-shun*
   *raw-app*))
```

A page opts into the ETag by answering `200` with `*swr-cache-control*` as its `Cache-Control` and no `Set-Cookie`:

```lisp
(setf (ningle:route *raw-app* "/posts/:id")
      (lambda (params)
        (setf (lack.response:response-headers ningle:*response*)
              (list :content-type "text/html" :cache-control *swr-cache-control*))
        (render-post (fetch-post (cdr (assoc :id params))))))
```

When a post changes, drop the data and bump the pages that show it:

```lisp
(revalidate-tag "post")
(revalidate-path (format nil "/posts/~a" id))
(revalidate-path "/posts")
```

The next request to those paths renders again and gets a new ETag. Every other page keeps answering `304`.

## deffetcher

```lisp
(deffetcher name lambda-list tags &body body)
```

Defines `name` with [function-cache](https://github.com/AccelerationNet/function-cache)'s `defcached`, keyed on its arguments, and registers its cache under each string in `tags`. `revalidate-tag` clears every cache registered under the tag and signals an error for a tag no fetcher carries.

`*caching*` turns the fetchers' caches off while it is `nil`: every call runs the body and nothing is kept. Set it to `nil` in development, where content should show up on the next reload. Other `defcached` functions are not affected.

## revalidate-path and page-version

`page-version` returns how many times a path has been revalidated, starting at `0`. `revalidate-path` adds one. The middleware builds its ETag from that number, so bumping it makes every tag issued for that path stale.

## *mw-shun*

The middleware handles a request when it is `GET` or `HEAD`, and has no query string. Its ETag is `W/"<build-id>.<version>"`. `renew-build-id` replaces the build id, which invalidates every path at once.

Path versions start over when the process does, so a process must not reuse the build id of an earlier one. The build id is taken when the code loads and renewed when an image dumped with UIOP starts. An image dumped any other way should call `renew-build-id` at startup.

| Option | Default | Meaning |
|---|---|---|
| `:version` | `#'page-version` | Function of a path returning its version. |
| `:cache-control` | `*swr-cache-control*` | The header a `304` carries and, by default, the one a `200` must carry to be tagged. |
| `:taggable-p` | opt-in check | Function of a response deciding whether it gets an ETag. |

The `304` short-circuits the app, so only stamp pages whose content changes solely through `revalidate-path` or `renew-build-id`. A page that varies per request must answer with another `Cache-Control`, or carry a query string.

To keep whole subtrees out, such as assets and an API, and to turn the middleware off in development, compose it with [lack-mw](https://github.com/skyizwhite/lack-mw)'s `mw-except` and `with-args`. `lack:builder` drops a middleware that evaluates to `nil`.

```lisp
(defparameter *app*
  (lack:builder
   (unless (dev-mode-p)
     (mw-except '("/assets/*" "/api/*")
       (with-args *mw-shun* :cache-control "public, max-age=60")))
   *raw-app*))
```

## License

Licensed under the MIT License.

© 2026 Akira Tempaku
