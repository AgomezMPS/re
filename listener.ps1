# agent.ps1 - PC-3: Se conecta a PC-2 y reenvía a servicio local

param(
    [string]$PC2Address = "IP_DE_PC2",  # IP pública o del túnel rathole de PC-2
    [int]$PC2Port = 9999,
    [string]$RepoUrl = "https://raw.githubusercontent.com/AgomezMPS/re/main/hash"
)

# Descargar identificador/hash
try {
    $hash = Invoke-RestMethod -Uri $RepoUrl -TimeoutSec 10
    Write-Host "[*] Identificador obtenido: $hash"
} catch {
    Write-Error "No se pudo obtener el identificador"
    exit 1
}

# Conectar a PC-2
while ($true) {
    try {
        Write-Host "[*] Conectando a $PC2Address`:$PC2Port..."
        $client = New-Object System.Net.Sockets.TcpClient($PC2Address, $PC2Port)
        $stream = $client.GetStream()
        $writer = New-Object System.IO.StreamWriter($stream)
        $reader = New-Object System.IO.StreamReader($stream)
        
        # Enviar identificador
        $writer.WriteLine($hash)
        $writer.Flush()
        
        Write-Host "[+] Conectado. Esperando comandos..."
        
        # Escuchar comandos de PC-2
        while ($client.Connected) {
            if ($stream.DataAvailable) {
                $cmd = $reader.ReadLine()
                Write-Host "[<] Recibido: $cmd"
                
                # Procesar comando "CONNECT localhost:80"
                if ($cmd -match "^CONNECT\s+(.+):(\d+)$") {
                    $targetHost = $matches[1]
                    $targetPort = [int]$matches[2]
                    
                    # Establecer túnel local
                    $local = New-Object System.Net.Sockets.TcpClient($targetHost, $targetPort)
                    $localStream = $local.GetStream()
                    
                    $writer.WriteLine("CONNECTED")
                    $writer.Flush()
                    
                    # Forwarding bidireccional
                    $buf = New-Object byte[] 4096
                    while ($client.Connected -and $local.Connected) {
                        if ($stream.DataAvailable) {
                            $read = $stream.Read($buf, 0, $buf.Length)
                            if ($read -gt 0) {
                                $localStream.Write($buf, 0, $read)
                            }
                        }
                        if ($localStream.DataAvailable) {
                            $read = $localStream.Read($buf, 0, $buf.Length)
                            if ($read -gt 0) {
                                $stream.Write($buf, 0, $read)
                            }
                        }
                        Start-Sleep -Milliseconds 10
                    }
                    
                    $local.Close()
                }
            }
            Start-Sleep -Milliseconds 100
        }
        
    } catch {
        Write-Host "[!] Error: $_"
        Start-Sleep -Seconds 5
    } finally {
        if ($client) { $client.Close() }
    }
}
