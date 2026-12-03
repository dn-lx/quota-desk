# Palette entries are kept together so changing styles never changes the quota data.
function Color([string]$Hex) { [Drawing.ColorTranslator]::FromHtml($Hex) }

function New-WidgetTheme($Paper, $Card, $Text, $Muted, $Track, $Warning, $Edge, $Accents,
        $Font = 'Segoe UI', $Radius = 0, $Meter = 4, $Studs = $false) {
    $providerColors = @{}
    $names = @($script:Providers.Values)
    for ($i = 0; $i -lt $names.Count; $i++) { $providerColors[$names[$i]] = Color $Accents[$i] }
    @{
        Paper = Color $Paper; Card = Color $Card; Text = Color $Text; Muted = Color $Muted
        Track = Color $Track; Warning = Color $Warning; Edge = Color $Edge
        Accents = $providerColors; Font = $Font; Radius = $Radius; Meter = $Meter; Studs = $Studs
    }
}

$script:Themes = [ordered]@{
    Modern = New-WidgetTheme '#111820' '#1D2935' '#F3F6FB' '#B4C0CE' '#415164' '#FFD18D' '#5E9FBF' @('#78D9BC','#FFB48C','#AFC2FF','#DBB8F4') -Radius 8
    'Neon Noir' = New-WidgetTheme '#100D14' '#211622' '#FFF0D7' '#D5B6C5' '#694156' '#FFB54A' '#E66871' @('#FFD166','#FF9CA8','#79DBE3','#F5A9F2') -Font 'Consolas'
    Brick = New-WidgetTheme '#163876' '#FFECB1' '#27292F' '#4E4652' '#B9A87C' '#9E2818' '#FFCB22' @('#116534','#AD281E','#244899','#682865') -Font 'Segoe UI Black' -Radius 4 -Meter 6 -Studs $true
    Cartoon = New-WidgetTheme '#D6EBFA' '#FFF9ED' '#31274D' '#544467' '#CDC2D9' '#A33041' '#8256B8' @('#196D61','#9C4130','#3C5698','#754192') -Font 'Comic Sans MS' -Radius 13 -Meter 5
    Terminal = New-WidgetTheme '#08120E' '#13241A' '#D7F9D8' '#A7C7AF' '#375442' '#FFE088' '#59B881' @('#9CF6AE','#C0E892','#8FE2C2','#D3EAA7') -Font 'Consolas'
    Paper = New-WidgetTheme '#E6DDC8' '#FFFDF4' '#29241D' '#5E5343' '#CDBDA4' '#943F24' '#8A7050' @('#27604D','#964535','#3B5684','#744C72') -Font 'Georgia' -Radius 2
    'High Contrast' = New-WidgetTheme '#000000' '#161616' '#FFFFFF' '#E5E5E5' '#727272' '#FFDB4E' '#FFFFFF' @('#FFFFFF','#FFFFFF','#FFFFFF','#FFFFFF') -Meter 6
}
