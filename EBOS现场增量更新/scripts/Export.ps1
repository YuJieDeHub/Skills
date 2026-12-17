# 按项目实际 Maven 模块导出，禁止自动切换到其他项目
param(
    # 当前工程、聚合工程或单模块根目录
    [Parameter(Mandatory)][string]$Root,
    # 相对 Root 的变更路径，保留所有中间目录
    [Parameter(Mandatory)][string[]]$Files,
    # 默认使用系统桌面，兼容桌面重定向
    [string]$OutputDir = [Environment]::GetFolderPath('DesktopDirectory'),
    # 仅列出已核实按原路径原样打包的资源文件。
    [string[]]$DirectResources = @()
)
$ErrorActionPreference = 'Stop'
# 将所有输入限制在指定根目录下，按实际文件创建目录。
$project = (Get-Item -LiteralPath $Root).FullName
# 统一直拷清单中的路径分隔符，按完整路径精确匹配。
$directPaths = @{}
foreach ($resource in $DirectResources) {
    $directPaths[$resource.Replace('/','\')] = $true
}
$plan = @{}
$metadata = @{}
$warRoots = @{}
$owners = @{}
# 合并重复输入，阻止不同文件落在同一现场路径
function Add-Entry([string]$key,[string]$file) {
    if ($plan.ContainsKey($key) -and $plan[$key] -cne $file) { throw "现场路径冲突 $key" }
    $plan[$key]=$file
}
# 第一遍识别本次实际涉及的模块，不依赖固定项目名和模块层级
$records = foreach ($item in $Files) {
    $path = $item.Replace('/','\')
    if ($path -match '(^|\\)\.{1,2}(\\|$)|[:*?]|\\\\|^\\') { throw "路径无效 $item" }
    if ($path -notmatch '^(?:(.+?)\\)?(src\\main\\(?:java|resources|webapp)|target\\classes)\\(.+)$') { throw "无法映射文件 $item" }
    $module,$kind,$rel = $Matches[1],$Matches[2],$Matches[3]
    $moduleDir = if ($module) { Join-Path $project $module } else { $project }
    # 每个模块只读取一次自身 POM，避免错误使用父项目的制品名
    if (!$metadata.ContainsKey($moduleDir)) {
        $pom = Join-Path $moduleDir 'pom.xml'
        $xml = New-Object System.Xml.XmlDocument
        $xml.XmlResolver = $null
        $xml.Load($pom)
        $id = ([string]$xml.project.artifactId).Trim()
        $type = ([string]$xml.project.packaging).Trim()
        if (!$type) { $type='jar' }
        if ($type -notin @('war','jar') -or $id -notmatch '^[a-zA-Z0-9_\p{L}-][a-zA-Z0-9_.\p{L}-]*$') { throw "请核实模块打包方式或实际制品名 $pom" }
        if ($owners.ContainsKey($id) -and $owners[$id] -ne $moduleDir) { throw "存在同名制品，请分开导出 $id" }
        $owners[$id]=$moduleDir
        $metadata[$moduleDir]=@{Id=$id;Type=$type}
        if ($type -eq 'war') { $warRoots[$moduleDir]=$id }
    }
    $source=Get-Item -LiteralPath (Join-Path $project $path)
    if ($source.PSIsContainer) { throw "需要指定文件 $item" }
    [pscustomobject]@{Dir=$moduleDir;Kind=$kind;Rel=$rel;Source=$source;Item=$item}
}
# 第二遍按打包类型决定归属，单 WAR 直接使用输出根目录，多 WAR 按制品分开
foreach ($record in $records) {
    $moduleDir,$kind,$rel,$source,$item=$record.Dir,$record.Kind,$record.Rel,$record.Source,$record.Item
    $info=$metadata[$moduleDir]
    $prefix=if ($warRoots.Count -gt 1) { $info.Id+'\' } else { '' }
    if ($kind -eq 'src\main\webapp') {
        if ($info.Type -ne 'war') { throw "请确认非 WAR 模块的页面去向 $item" }
        Add-Entry ($prefix+$rel) $source.FullName
        continue
    }
    # JAR 保留内部包路径，WAR 统一放入各应用的类目录
    $base=if ($info.Type -eq 'jar') { '放在'+$info.Id+'的jar包\' } else { $prefix+'WEB-INF\classes\' }
    # 仅对明确指定的原样打包资源使用当前文件，保留 JAR 或 WAR 内部路径。
    if ($kind -eq 'src\main\resources' -and $directPaths.ContainsKey($item.Replace('/','\'))) {
        Add-Entry ($base+$rel) $source.FullName
        continue
    }
    if ($kind -eq 'src\main\java') {
        if ($rel -notmatch '\.java$') { throw "请确认 Java 资源映射 $item" }
        $rel = [IO.Path]::ChangeExtension($rel,'class')
    }
    $compiled = Join-Path $moduleDir "target\classes\$rel"
    if (!(Test-Path -LiteralPath $compiled -PathType Leaf)) { throw "缺少编译产物 $compiled" }
    $main = Get-Item -LiteralPath $compiled
    if ($main.LastWriteTimeUtc -lt $source.LastWriteTimeUtc) { throw "编译产物早于源文件 $item" }
    Add-Entry ($base+$rel) $main.FullName
    # 收集相同前缀的内部类、匿名类和嵌套类，避免匹配其他同名前缀的业务类
    if ($main.Extension -eq '.class') {
        $innerPrefix = $main.BaseName + '$'
        foreach ($child in (Get-ChildItem -LiteralPath $main.DirectoryName -File -Filter '*.class')) {
            if ($child.Name.StartsWith($innerPrefix,[StringComparison]::Ordinal)) {
                if ($child.LastWriteTimeUtc -lt $source.LastWriteTimeUtc -and $kind -eq 'src\main\java') { throw "请核对旧内部类 $($child.Name)" }
                Add-Entry ($base+$rel.Substring(0,$rel.Length-$main.Name.Length)+$child.Name) $child.FullName
            }
        }
    }
}
# 独立建立临时目录，全部复制成功后才以正式名称交付
if (!$plan.Count) { throw '未选择增量文件' }
$label = 'EBOS现场增量更新_' + (Get-Date -Format 'yyyyMMdd_HHmmss_fff')
$stage = Join-Path $OutputDir ($label + '_未完成')
$final = Join-Path $OutputDir $label
if ((Test-Path -LiteralPath $final) -or (Test-Path -LiteralPath $stage)) { throw '输出目录已存在' }
[void][IO.Directory]::CreateDirectory($OutputDir)
# 仅创建暂存根目录，避免引入模板空目录和 SQL 占位文件。
[void][IO.Directory]::CreateDirectory($stage)
# 逐个创建实际更新文件的父目录并核对复制内容。
foreach ($key in ($plan.Keys | Sort-Object)) {
    $dest = Join-Path $stage $key
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
    [IO.File]::Copy($plan[$key],$dest,$false)
    if ((Get-FileHash -LiteralPath $dest).Hash -ne (Get-FileHash -LiteralPath $plan[$key]).Hash) { throw "复制内容不一致 $key" }
}
[IO.Directory]::Move($stage,$final)
# 返回实际文件清单，便于区分应用覆盖和 JAR 内替换
[pscustomobject]@{Output=$final;Count=$plan.Count;Files=@($plan.Keys | Sort-Object)}

