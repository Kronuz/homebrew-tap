class Nginx < Formula
  desc "HTTP(S) server and reverse proxy, and IMAP/POP3 proxy server"
  homepage "https://nginx.org/"
  # Use "mainline" releases only (odd minor version number), not "stable"
  # See https://www.nginx.com/blog/nginx-1-12-1-13-released/ for why
  url "https://nginx.org/download/nginx-1.15.3.tar.gz"
  sha256 "9391fb91c3e2ebd040a4e3ac2b2f0893deb6232edc30a8e16fcc9c3fa9d6be85"
  head "https://hg.nginx.org/nginx/", :using => :hg

  option "with-passenger", "Compile with support for Phusion Passenger module"

  depends_on "openssl" # don't switch to 1.1 until passenger is switched, too
  depends_on "pcre"
  depends_on "passenger" => :optional
  depends_on "lua@5.1"

  resource "headers-more-nginx-module" do
    url "https://github.com/openresty/headers-more-nginx-module.git",
        :tag => "v0.33"
  end

  resource "nginx_mod_h264_streaming" do
    url "http://h264.code-shop.com/download/nginx_mod_h264_streaming-2.2.7.tar.gz"
    sha256 "6d974ba630cef59de1f60996c66b401264a345d25988a76037c2856cec756c19"
  end

  resource "nginx-push-stream-module" do
    url "https://github.com/wandenberg/nginx-push-stream-module.git",
        :tag => "0.5.4"
  end

  resource "ngx_devel_kit" do
    url "https://github.com/simpl/ngx_devel_kit.git",
        :tag => "v0.3.0"
  end

  resource "lua-nginx-module" do
    url "https://github.com/openresty/lua-nginx-module.git",
        :tag => "v0.10.13"
  end

  resource "echo-nginx-module" do
    url "https://github.com/openresty/echo-nginx-module.git",
        :tag => "v0.61"
  end

  def install
    resource("headers-more-nginx-module").stage do |staging|
      @headers_more_nginx_module = Dir.pwd
      staging.retain!
    end

    resource("nginx_mod_h264_streaming").stage do |staging|
      @nginx_mod_h264_streaming = Dir.pwd
      p = Patch.create(:p2, :DATA)
      p.path = Pathname.new(__FILE__).expand_path
      p.apply
      staging.retain!
    end

    resource("nginx-push-stream-module").stage do |staging|
      @nginx_push_stream_module = Dir.pwd
      staging.retain!
    end

    resource("ngx_devel_kit").stage do |staging|
      @ngx_devel_kit = Dir.pwd
      staging.retain!
    end

    resource("lua-nginx-module").stage do |staging|
      @lua_nginx_module = Dir.pwd
      staging.retain!
    end

    resource("echo-nginx-module").stage do |staging|
      @echo_nginx_module = Dir.pwd
      staging.retain!
    end

    # Changes default port to 8080
    inreplace "conf/nginx.conf" do |s|
      s.gsub! "listen       80;", "listen       8080;"
      s.gsub! "    #}\n\n}", "    #}\n    include servers/*;\n}"
    end

    openssl = Formula["openssl"]
    pcre = Formula["pcre"]

    cc_opt = "-I#{pcre.opt_include} -I#{openssl.opt_include}"
    ld_opt = "-L#{pcre.opt_lib} -L#{openssl.opt_lib}"

    args = %W[
      --prefix=#{prefix}
      --sbin-path=#{bin}/nginx
      --with-cc-opt=#{cc_opt}
      --with-ld-opt=#{ld_opt}
      --conf-path=#{etc}/nginx/nginx.conf
      --pid-path=#{var}/run/nginx.pid
      --lock-path=#{var}/run/nginx.lock
      --http-client-body-temp-path=#{var}/run/nginx/client_body_temp
      --http-proxy-temp-path=#{var}/run/nginx/proxy_temp
      --http-fastcgi-temp-path=#{var}/run/nginx/fastcgi_temp
      --http-uwsgi-temp-path=#{var}/run/nginx/uwsgi_temp
      --http-scgi-temp-path=#{var}/run/nginx/scgi_temp
      --http-log-path=#{var}/log/nginx/access.log
      --error-log-path=#{var}/log/nginx/error.log
      --with-debug
      --with-http_addition_module
      --with-http_auth_request_module
      --with-http_dav_module
      --with-http_degradation_module
      --with-http_flv_module
      --with-http_gunzip_module
      --with-http_gzip_static_module
      --with-http_mp4_module
      --with-http_random_index_module
      --with-http_realip_module
      --with-http_secure_link_module
      --with-http_slice_module
      --with-http_ssl_module
      --with-http_stub_status_module
      --with-http_sub_module
      --with-http_v2_module
      --with-ipv6
      --with-mail
      --with-mail_ssl_module
      --with-pcre
      --with-pcre-jit
      --with-stream
      --with-stream_realip_module
      --with-stream_ssl_module
      --with-stream_ssl_preread_module
      --with-http_xslt_module=dynamic
      --with-http_image_filter_module=dynamic
      --with-http_geoip_module=dynamic
      --with-stream_geoip_module=dynamic
      --with-threads
      --with-compat
      --add-module=#{@headers_more_nginx_module}
      --add-module=#{@nginx_mod_h264_streaming}
      --add-module=#{@nginx_push_stream_module}
      --add-module=#{@ngx_devel_kit}
      --add-module=#{@lua_nginx_module}
      --add-module=#{@echo_nginx_module}
    ]

    if build.with? "passenger"
      nginx_ext = `#{Formula["passenger"].opt_bin}/passenger-config --nginx-addon-dir`.chomp
      args << "--add-module=#{nginx_ext}"
    end

    if build.head?
      system "./auto/configure", *args
    else
      system "./configure", *args
    end

    system "make", "install"
    if build.head?
      man8.install "docs/man/nginx.8"
    else
      man8.install "man/nginx.8"
    end
  end

  def post_install
    (etc/"nginx/servers").mkpath
    (var/"run/nginx").mkpath

    # nginx's docroot is #{prefix}/html, this isn't useful, so we symlink it
    # to #{HOMEBREW_PREFIX}/var/www. The reason we symlink instead of patching
    # is so the user can redirect it easily to something else if they choose.
    html = prefix/"html"
    dst = var/"www"

    if dst.exist?
      html.rmtree
      dst.mkpath
    else
      dst.dirname.mkpath
      html.rename(dst)
    end

    prefix.install_symlink dst => "html"

    # for most of this formula's life the binary has been placed in sbin
    # and Homebrew used to suggest the user copy the plist for nginx to their
    # ~/Library/LaunchAgents directory. So we need to have a symlink there
    # for such cases
    if rack.subdirs.any? { |d| d.join("sbin").directory? }
      sbin.install_symlink bin/"nginx"
    end
  end

  def passenger_caveats; <<~EOS
    To activate Phusion Passenger, add this to #{etc}/nginx/nginx.conf, inside the 'http' context:
      passenger_root #{Formula["passenger"].opt_libexec}/src/ruby_supportlib/phusion_passenger/locations.ini;
      passenger_ruby /usr/bin/ruby;
  EOS
  end

  def caveats
    s = <<~EOS
      Docroot is: #{var}/www

      The default port has been set in #{etc}/nginx/nginx.conf to 8080 so that
      nginx can run without sudo.

      nginx will load all files in #{etc}/nginx/servers/.
    EOS
    s << "\n" << passenger_caveats if build.with? "passenger"
    s
  end

  service do
    run [opt_bin/"nginx", "-g", "daemon off;"]
    working_dir HOMEBREW_PREFIX
  end

  test do
    (testpath/"nginx.conf").write <<~EOS
      worker_processes 4;
      error_log #{testpath}/error.log;
      pid #{testpath}/nginx.pid;

      events {
        worker_connections 1024;
      }

      http {
        client_body_temp_path #{testpath}/client_body_temp;
        fastcgi_temp_path #{testpath}/fastcgi_temp;
        proxy_temp_path #{testpath}/proxy_temp;
        scgi_temp_path #{testpath}/scgi_temp;
        uwsgi_temp_path #{testpath}/uwsgi_temp;

        server {
          listen 8080;
          root #{testpath};
          access_log #{testpath}/access.log;
          error_log #{testpath}/error.log;
        }
      }
    EOS
    system bin/"nginx", "-t", "-c", testpath/"nginx.conf"
  end
end

__END__
--- ../nginx_mod_h264_streaming-2.2.7/src/ngx_http_streaming_module.c.orig  2010-05-24 18:04:43.000000000 +0400
+++ ../nginx_mod_h264_streaming-2.2.7/src/ngx_http_streaming_module.c 2010-05-24 18:05:02.000000000 +0400
@@ -155,10 +155,6 @@
   }
 
   /* TODO: Win32 */
-  if (r->zero_in_uri)
-  {
-    return NGX_DECLINED;
-  }
 
   rc = ngx_http_discard_request_body(r);
 
