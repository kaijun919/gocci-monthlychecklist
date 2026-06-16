param([switch]$NoBrowser)

$ErrorActionPreference = "Stop"
$port = 8080
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, $port)

$mimeTypes = @{
  ".html" = "text/html; charset=utf-8"
  ".json" = "application/manifest+json; charset=utf-8"
  ".js"   = "text/javascript; charset=utf-8"
  ".png"  = "image/png"
}

$listener.Start()
Write-Host "Gocci Checklist: http://localhost:$port/"
Write-Host "Press Ctrl+C to stop."
if (-not $NoBrowser) {
  Start-Process "http://localhost:$port/"
}

try {
  while ($true) {
    $client = $listener.AcceptTcpClient()
    try {
      $stream = $client.GetStream()
      $reader = [System.IO.StreamReader]::new(
        $stream,
        [System.Text.Encoding]::ASCII,
        $false,
        1024,
        $true
      )
      $requestLine = $reader.ReadLine()
      while ($reader.ReadLine()) {}

      $requestPath = if ($requestLine -match "^GET\s+([^\s?]+)") {
        [Uri]::UnescapeDataString($Matches[1])
      } else {
        "/"
      }

      if ($requestPath -eq "/") { $requestPath = "/index.html" }
      $relativePath = $requestPath.TrimStart("/").Replace("/", [IO.Path]::DirectorySeparatorChar)
      $filePath = [IO.Path]::GetFullPath((Join-Path $root $relativePath))
      $rootPath = [IO.Path]::GetFullPath($root) + [IO.Path]::DirectorySeparatorChar

      if ($filePath.StartsWith($rootPath, [StringComparison]::OrdinalIgnoreCase) -and
          [IO.File]::Exists($filePath)) {
        $body = [IO.File]::ReadAllBytes($filePath)
        $extension = [IO.Path]::GetExtension($filePath).ToLowerInvariant()
        $contentType = if ($mimeTypes.ContainsKey($extension)) {
          $mimeTypes[$extension]
        } else {
          "application/octet-stream"
        }
        $header = "HTTP/1.1 200 OK`r`nContent-Type: $contentType`r`nContent-Length: $($body.Length)`r`nConnection: close`r`n`r`n"
      } else {
        $body = [Text.Encoding]::UTF8.GetBytes("404 Not Found")
        $header = "HTTP/1.1 404 Not Found`r`nContent-Type: text/plain; charset=utf-8`r`nContent-Length: $($body.Length)`r`nConnection: close`r`n`r`n"
      }

      $headerBytes = [Text.Encoding]::ASCII.GetBytes($header)
      $stream.Write($headerBytes, 0, $headerBytes.Length)
      $stream.Write($body, 0, $body.Length)
    } finally {
      $client.Dispose()
    }
  }
} finally {
  $listener.Stop()
}
