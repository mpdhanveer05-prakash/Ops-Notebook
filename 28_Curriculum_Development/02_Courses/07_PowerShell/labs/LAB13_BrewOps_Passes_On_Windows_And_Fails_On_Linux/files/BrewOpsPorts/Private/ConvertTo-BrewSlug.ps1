function ConvertTo-BrewSlug {
    param([string]$Text)
    ($Text.ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-')
}
