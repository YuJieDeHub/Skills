# Skills

这里收录可在 Codex 中使用的开发技能。每个技能独立存放，包含使用说明、入口配置和配套脚本。可以按需安装单个技能，也可以直接使用其中的脚本。

| 技能 | 调用名称 | 用途 |
| --- | --- | --- |
| [EBOS 现场增量更新](./EBOS现场增量更新/SKILL.md) | `$ebos-incremental-update` | 将指定变更整理成 WAR 覆盖文件和 JAR 内部替换文件，默认输出到桌面 |

[快速开始](#快速开始) · [安装与更新](#安装与更新) · [手动导出](#手动导出) · [现场替换](#现场替换) · [常见问题](#常见问题)

## 快速开始

如果已经安装技能，在目标 EBOS 工程中打开 Codex，直接发送下面的请求。

> 使用 $ebos-incremental-update，把本次对话中修改的文件整理到桌面。只保留现场需要替换的文件和目录。请在回复中列出目标应用、JAR 文件名和内部路径。

如果同一个工作区里有多个项目，或者本次只发布部分功能，请明确指定项目、版本范围或文件清单。

| 使用场景 | 可以这样提问 |
| --- | --- |
| 按版本整理 | 使用 $ebos-incremental-update，提取当前项目从 v1.2.0 到 v1.2.1 的变更，单独列出现场需要删除的文件。 |
| 只更新页面 | 使用 $ebos-incremental-update，只导出本次菜单实际使用的 JSP 和 JS，请先核对控制器和视图路径。 |
| 只更新映射 | 使用 $ebos-incremental-update，导出订单查询的 MyBatis XML，确认目标 JAR 和内部路径。 |
| 整理工作区 | 使用 $ebos-incremental-update，整理当前项目已暂存、未暂存和新增的业务文件，排除本地配置与无关改动。 |

**导出范围由本次发布需求决定。** 当多个目录存在同名 JSP 时，先核对菜单地址、控制器返回的视图和 Spring MVC 视图前缀。文件被打进 WAR 只能说明它随包发布，不能证明菜单会用到它。

## 安装与更新

以下步骤适用于 Windows PowerShell。用 Git 管理技能仓库，导出脚本本身也可用于 SVN 工作副本中的标准 Maven 工程。

### 1. 获取仓库

首次使用时执行下面的命令。如果桌面已有本仓库，直接使用现有目录，跳过克隆。

```powershell
# 使用系统实际桌面路径，兼容桌面重定向。
$desktop = [Environment]::GetFolderPath('DesktopDirectory')
$repo = Join-Path $desktop 'Skills'
git clone https://github.com/YuJieDeHub/Skills.git $repo
```

### 2. 让 Codex 发现技能

下面的命令在用户技能目录创建一个目录联接。联接指向仓库里的技能文件夹，因此更新仓库后无需重复复制。若技能已经安装，命令会保留已有目录。

```powershell
# 定位仓库里的技能目录，如仓库在其他位置，请调整路径。
$repo = Join-Path ([Environment]::GetFolderPath('DesktopDirectory')) 'Skills'
$source = Join-Path $repo 'EBOS现场增量更新'
$skills = Join-Path $HOME '.agents\skills'
$link = Join-Path $skills 'ebos-incremental-update'

# 先确认技能文件存在，再创建用户技能目录。
if (!(Test-Path -LiteralPath (Join-Path $source 'SKILL.md') -PathType Leaf)) {
    throw '未找到 SKILL.md，请核对仓库位置。'
}
New-Item -ItemType Directory -Path $skills -Force | Out-Null

# 保留现有安装，避免覆盖用户自己的技能。
if (Test-Path -LiteralPath $link) {
    Get-Item -LiteralPath $link | Select-Object FullName, LinkType, Target
} else {
    New-Item -ItemType Junction -Path $link -Target $source
}
```

新开一个 Codex 会话，输入 `$ebos-incremental-update` 查看技能是否可用。如果已有同名目录，检查上一步输出中的 `Target` 是否指向当前仓库。独立复制的目录不会随仓库自动更新。

### 3. 同步后续版本

```powershell
# 从远程 main 分支更新，遇到分叉时停止并保留本地历史。
$repo = Join-Path ([Environment]::GetFolderPath('DesktopDirectory')) 'Skills'
git -C $repo pull --ff-only origin main
```

## EBOS 现场增量更新

技能负责核实项目、确认变更范围、选择可用文件并说明现场替换位置。[Export.ps1](./EBOS现场增量更新/scripts/Export.ps1) 负责按传入的文件清单解析模块、复制文件和校验副本。脚本不会自行查找 Git 或 SVN 差异，也不会编译工程、连接服务器、修改线上 JAR 或执行 SQL。

### 文件如何映射

| 输入文件 | 导出时取用的内容 | 现场位置 |
| --- | --- | --- |
| `src/main/webapp/...` | 当前 JSP、JS、CSS 等页面资源 | 保留相对应用根目录的路径 |
| `src/main/java/...` | 对应的 `target/classes/.../*.class` 及匹配的内部类 | WAR 的 `WEB-INF/classes/` 或 JAR 内部包路径 |
| `src/main/resources/...` | 默认取 `target/classes/` 中对应文件 | 按所属 WAR 或 JAR 的资源路径放置 |
| 已核实原样打包的资源 | 同时列入 `-Files` 和 `-DirectResources` 后直接取当前文件 | 保留资源相对路径 |
| `target/classes/...` | 明确指定的已有构建产物 | 按模块打包类型放置 |

- **一个 WAR** 直接使用输出根目录。多个 WAR 按各自的 `artifactId` 分目录。
- **JAR 内部补丁** 使用 `放在<artifactId>的jar包` 目录。实际文件名可能带版本号，需以目标应用的依赖为准。
- **Java 变更** 会收集同名的 `类名$*.class`。同一源文件中的其他顶层类、生成类和受影响的调用方需另行核对。已删除的内部类要在现场单独处理。
- **资源直拷** 只适用于确认无需过滤、替换变量、转换编码或改变路径的文件。仅凭扩展名为 XML 无法作出判断。
- **自定义打包** 涉及 `finalName`、资源重定位、前端构建或特殊插件时，应以目标版本的展开目录或归档条目为准。

## 手动导出

需要精确控制文件时，可以直接运行脚本。以下示例使用虚构工程 `D:\projects\demo`，请按实际项目修改路径和模块名。

### 脚本参数

| 参数 | 必填 | 含义 |
| --- | --- | --- |
| `-Root` | 是 | 工程根目录或单个 Maven 模块目录 |
| `-Files` | 是 | 相对于 `-Root` 的文件路径数组，保留完整模块层级，逐个指定文件 |
| `-OutputDir` | 否 | 输出父目录，默认为系统桌面，脚本在其下新建时间戳目录 |
| `-DirectResources` | 否 | 允许原样复制的资源路径数组，每个文件也必须出现在 `-Files` 中 |

### 示例一：同时更新一个页面和一个查询映射

假设 `demo-admin` 打包为 WAR，`demo-biz` 打包为 JAR，且已确认映射 XML 在构建时原样复制。

```powershell
# 指定导出脚本和业务工程根目录。
$repo = Join-Path ([Environment]::GetFolderPath('DesktopDirectory')) 'Skills'
$export = Join-Path $repo 'EBOS现场增量更新\scripts\Export.ps1'
$root = 'D:\projects\demo'

# 两条路径都相对于业务工程根目录。
$page = 'modules/demo-admin/src/main/webapp/WEB-INF/view/order/list.jsp'
$mapper = 'modules/demo-biz/src/main/resources/com/example/order/Order.map.xml'

# 仅允许已经核实的映射文件直接从资源目录复制。
$result = & $export -Root $root -Files @($page, $mapper) -DirectResources @($mapper)
$result | Format-List Output, Count, Files
```

输出示意如下。此次没有 JS、Java 类或 SQL 变更，因此不会生成相应的空目录和占位文件。

```text
EBOS现场增量更新_20261217_143000_125/
├── WEB-INF/
│   └── view/order/list.jsp
└── 放在demo-biz的jar包/
    └── com/example/order/Order.map.xml
```

### 示例二：导出已编译的 Java 类

沿用上例的 `$export` 和 `$root`。传入 Java 源文件路径后，脚本会按相对路径查找对应的 class 文件。

```powershell
# 仅在目标版本已完成构建后使用。
$service = 'modules/demo-biz/src/main/java/com/example/order/OrderService.java'
$result = & $export -Root $root -Files @($service) -OutputDir 'D:\releases'
$result | Format-List Output, Count, Files
```

如果构建目录中存在 `OrderService$1.class` 或 `OrderService$Validator.class`，脚本也会收集这些文件。时间戳只能帮助识别部分过期文件，仍需确认产物属于本次发布版本。

### 如何判断导出结果

成功后，`Output` 返回输出目录，`Count` 返回文件数，`Files` 列出相对路径。脚本先在带有 `_未完成` 后缀的目录中复制文件，核对源文件和副本的哈希后再改为正式目录名。哈希一致仅证明复制内容一致。

直接运行脚本时，遇到缺失、过期或路径冲突的文件会停止。通过技能整理时，可以先排除阻塞项，单独导出其余文件，并在对话中明确缺失内容。**存在未解决的依赖时，请勿将部分结果作为完整版本发布。**

## 现场替换

1. **确认目标版本。** 核对应用名、部署方式、WAR 展开目录和目标 JAR 的完整文件名，备份将被替换的文件与原始 JAR。
2. **替换页面。** 例如将 `WEB-INF/view/order/list.jsp` 放到目标应用的同一相对位置。若由发布系统统一管理 WAR，请按该系统的流程更新制品。
3. **替换 JAR 条目。** 假设实际依赖为 `WEB-INF/lib/demo-biz-1.2.1.jar`，将示例中的 XML 放到该 JAR 内的 `com/example/order/Order.map.xml`。外层的 `放在demo-biz的jar包` 仅用于识别目标，不写入 JAR。
4. **处理额外变更。** 仅在有明确 SQL 变更时整理 `要执行的sql.txt`。环境配置按脱敏差异手动合并。删除或重命名涉及的旧文件在对话中单列，脚本不会删除现场文件。
5. **验证与回退。** 按现场流程完成必要的重载或重启，核对页面、查询结果及应用日志。如需回退，恢复同一版本的页面和依赖。涉及数据库变更时，另按对应的数据库回退方案处理。

更新目录只保留实际需要交付的文件及父目录。待确认项、操作说明和文件清单留在对话中。仓库 `assets/` 下保留的历史模板不会随脚本导出。

## 常见问题

| 现象 | 处理方法 |
| --- | --- |
| 找不到技能 | 检查用户技能目录中的联接目标，以及目标目录下是否直接包含 `SKILL.md`。 |
| 提示“无法映射文件” | 检查 `-Root` 和文件相对路径是否匹配，去掉盘符、开头的 `./`、通配符及重复模块层级。 |
| 提示“缺少编译产物”或“编译产物早于源文件” | 确认目标版本的构建结果。Java 类需要有效的 class 文件。原样打包的资源经核实后可使用 `-DirectResources`。 |
| 提示“现场路径冲突” | 检查多个模块是否写入同一目标路径，必要时按应用分开导出。 |
| 为什么没有生成整个 JAR？ | 默认只交付变更条目。确需替换完整依赖时，请明确目标版本和应用，并避免同时交付同一 JAR 的内部补丁。 |
| 为什么没有空目录、更新说明或 SQL 模板？ | 目录按实际文件创建。没有对应变更就不生成，只有删除项时直接在对话中列出。 |

## 仓库维护

新增技能时，为其创建独立目录，并在本文开头的技能表中登记调用名称和用途。建议将可复用的操作规则写入 `SKILL.md`，将可重复执行的步骤放入脚本，示例采用虚构项目和脱敏数据。

```text
Skills/
├── README.md
└── EBOS现场增量更新/
    ├── SKILL.md             技能触发条件、工作流程与交付规则
    ├── agents/openai.yaml   显示名称、简介与默认提示语
    ├── scripts/Export.ps1   Windows PowerShell 导出脚本
    └── assets/              历史模板资源
```

提交前请检查文件清单，避免将业务项目源码、现场更新包、口令、私钥、访问令牌或客户环境配置提交到技能仓库。
