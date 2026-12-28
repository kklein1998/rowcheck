# RowCheck · 重复编号的 CSV 明细核对

同一个编号下可以有多条明细。给出新旧两份 UTF-8 CSV 和一个或多个分组列名，程序按完整内容抵消相同行，把确定的变化与需要人工核对的记录分开。库和命令行均使用 MoonBit，仅依赖标准库。运行时只读取指定文件，向标准输出写 JSON。

本仓库提供命令行原型和可复用的核对函数，全部示例均为合成数据。

## 运行样例

在包含 `moon.mod` 的目录中运行。已在 Windows x64 上用 `moonc v1.0.0-rc3+59b6157b9` 验证。默认目标为 `wasm`，使用工具链自带的 `moonrun`。需要与该版本兼容的 [MoonBit 工具链](https://www.moonbitlang.com/download/) 和已编译的标准库。

```sh
moon run --frozen cmd/main -- --key 编号 examples/before.csv examples/after.csv
```

将 `编号` 换成要分组的列名，随后依次给出旧表和新表路径。路径或列名中有空格时请加引号。`--help` 可查看用法。默认成功返回 0，包括存在冲突的情况。参数、读文件、编码或表格结构错误返回 2，诊断写入标准错误，标准输出为空。判断能否自动使用结果时要检查 `conflicts`。

### 在自动化任务里检查差异

```sh
moon run --frozen cmd/main -- --check --summary --key 编号 examples/before.csv examples/after.csv
```

加 `--check` 时，核对一致返回 0，发现增删、修改或待核对组返回 1，输入错误仍返回 2。前两种情况都会写出正常报告。上面的样例有差异，应当返回 1。纯粹重排行列不会触发差异。库调用为 `report.has_differences()`。

### 如何读结果

[旧表](examples/before.csv) 和 [新表](examples/after.csv) 分别有 6 条合成明细。列名相同，顺序不同。[预期 JSON](examples/expected.json) 按旧表的 `columns` 解读两侧所有 `cells`，每个值都是字符串。

| 编号 | 结果 | 回表核查 |
| --- | --- | --- |
| `001` | 1 条抵消，另 1 条的数量从 `03` 改为 `04` | 旧表第 2 条记录从第 3 行开始，新表第 3 条记录从第 4 行开始 |
| `002` | 1 组冲突，包含两边各 2 条候选记录 | 旧表第 5、6 行，新表第 2、7 行。无法确定红、蓝各对应哪一种新颜色 |
| `003` | 删除 1 条 | 旧表第 7 行 |
| `004` | 新增 1 条 | 新表第 8 行 |
| `01` | 抵消 1 条 | 和 `001` 分开核对 |

`record` 是表头之后从 1 数起的数据记录序号。`line` 是包括表头在内、从 1 数起的起始物理行号。引号内的换行会增加行号。样例中每一侧的记录数都能核回 6 条，分别是 2 条抵消、1 条修改、1 条单侧记录和 2 条冲突明细。

## 同一编号出现在不同门店

如果编号只在各自门店内唯一，可以重复指定 `--key`。例如，甲店和乙店各有一张 001 单，按编号核对时两边各余两条，无法确定对应关系。再按门店细分，甲店的纸从 2 变为 4，乙店的茶从 3 变为 7，甲店另一个条目保持不变。

```sh
moon run --frozen cmd/main -- --key store --key id examples/stores-old.csv examples/stores-new.csv
```

单列命令的 `key_column` 和 `key` 保持字符串格式。多列命令将它们表示为按参数次序排列的字符串数组。字段原样逐个比较，即使值里含有分隔符也不会混组。列名不能重复，键的每个部分都必须有值。调用库时使用 `@rowcheck.compare_keys(old, new, keys=["store", "id"])`，返回 `Comparison[Array[String]]`。

## 核对两种导出格式

文件来自不同系统时，可分别设置 `--before-sep` 和 `--after-sep`。取值为 `comma`、`tab`、`semicolon` 或 `pipe`，两侧默认都用逗号。未指定的分隔符留作普通内容。带引号的字段保留原始分隔符和换行。

```sh
moon run --frozen cmd/main -- --key store --key id --after-sep tab examples/stores-old.csv examples/stores-new.tsv
```

库调用可传 `options=@rowcheck.Options::new(after_sep='\t')`，也可指定 `before_sep`。键和其他字段都按原文精确比较。

## 配对名称不同的列

新系统将原来的 `id` 和 `qty` 改为“编号”和“数量”时，用 `--rename-after 新表原列名 旧表对应列名` 明确对应关系。两个映射同时生效，结果与英文版门店样例相同。

```sh
moon run --frozen cmd/main -- --key store --key id --rename-after 编号 id --rename-after 数量 qty examples/stores-old.csv examples/stores-relabelled.csv
```

库参数是 `options=@rowcheck.Options::new(rename_after=[("编号", "id"), ("数量", "qty")])`。映射只作用于新表的表头。分组列、忽略列和报告均用旧表列名。程序会拒绝不存在或重复指定的来源列，以及映射前后任一阶段的重名或空白列。

## 排除每次导出都会变化的列

每次导出的时间戳不同，会让本来相同的行全部显示为变化。用 `--ignore 导出时间` 排除这一列，重复该选项可排除多个列。库可传 `options=@rowcheck.Options::new(ignore=["导出时间"])`。

被排除的列仍参与输入结构检查，随后从核对和结果中移除。两个文件都必须包含这些列，不能忽略分组键或重复指定同一列。例如忽略“备注”后，备注不同的两行可能会被当成同一条明细。结果仍含其他原始字段，请按需保管。

## 只分享统计数字

```sh
moon run --frozen cmd/main -- --summary --key 编号 examples/before.csv examples/after.csv
```

`--summary` 仅输出计数，省去列名、键值和单元格内容。只需要统计时可调用 `@rowcheck.summarize(old, new, keys=["编号"])`，它直接按完整行的出现次数计算差额，省去逐条明细报告。已有报告仍可用 `report.summary()`。样例中 `changed` 是 1 条修改，`changed_fields` 是 1 个改动字段，`conflict_groups` 是 1 个待核对组。两侧待核对行数分别是 `conflict_before` 和 `conflict_after`，此例均为 2，别的表可能不同。

核对总行数时，旧表为抵消、修改、删除和旧侧待核对行数之和。新表为抵消、修改、新增和新侧待核对行数之和。本选项仅控制成功时的标准输出，报错信息可能含有文件路径或列名。

例如，同一编号有 100 条完全相同的旧记录，新表只有 96 条相同记录和 1 条不同的记录。此时抵消 96 条，余下 4 条旧记录与 1 条新记录组成 1 个待核对组。只看总数少了 3 条，无法推出究竟哪 3 条被删除。

## 找回被抵消的原始位置

```sh
moon run --frozen cmd/main -- --trace --key 编号 examples/before.csv examples/after.csv
```

`--trace` 或 `@rowcheck.audit(old, new, keys=["编号"])` 返回 `report` 与 `matched`。此时键统一用数组表示。样例中按旧表顺序，旧表第 1、6 条分别抵消新表第 4、2 条。每对位置都包含记录序号和物理起始行，修改与冲突留在 `report` 中。

重复副本按照出现次序抵消。指定忽略列时只保证参与核对的字段一致。位置对应关系用来重现程序的选择，无法证明两行来自同一笔业务。`--trace` 与 `--summary` 互斥，默认模式不会保存抵消清单。

## 把待核对位置交给同事

```sh
moon run --frozen cmd/main -- --review --key 编号 examples/before.csv examples/after.csv
```

同事已有同版本的原表时，可用 `--review` 或 `report.review()` 生成计数和待核对位置清单。样例中第 1 组要看旧表第 5、6 行和新表第 2、7 行。两边是整组候选，不能把两列按顺序一一配对。组号只在这次报告内有效，原表重新排序后须重新运行。

清单不含列名、分组键值或单元格，仍能看出表格规模和记录位置。它只列出冲突组，清单为空时仍可能存在明确的增删和修改。一次只选一种输出模式，`--check` 可与任何模式配合。

## 作为库调用

在另一个 MoonBit 项目根目录运行下面的命令，添加 [Mooncakes 上的 RowCheck](https://mooncakes.io/docs/kklein1998/rowcheck)。

```sh
moon add kklein1998/rowcheck
```

在调用方的包目录里，把 `"kklein1998/rowcheck"` 加入 `moon.pkg` 的 `import`。下例只在测试中调用，使用 `import { "kklein1998/rowcheck" } for "test"` 即可。调用者可直接读取 `Report` 中的数组，遇到输入错误时捕获 `@rowcheck.Invalid(message)`。接口和报告类型见 [compare.mbt](compare.mbt)，记录位置和输入错误见 [csv.mbt](csv.mbt)。

```moonbit
test "same id, one remaining pair" {
  let r = @rowcheck.compare("id,n\nA,1\nA,2", "n,id\n3,A\n1,A", key="id")
  assert_eq(r.unchanged, 1)
  assert_eq(r.changed[0].fields[0].after, "3")
  assert_true(r.conflicts.is_empty())
}
```

## 核对规则

1. [csv.mbt](csv.mbt) 区分字段起点、普通字段、引号内和闭引号后四种状态。记录数据起始行，按表头检查宽度和键值。
2. [compare.mbt](compare.mbt) 将新表列映射到旧表顺序。以含键的完整字符串数组索引新表位置，字段边界保留。相同行分别出现 `m` 和 `n` 次时，两边各消去最先出现的 `min(m,n)` 条。完全相同的副本无法区分，保留位置遵循这一顺序约定。
3. 按指定列对剩余记录分组。仅旧表有记录时全部放入 `removed`，仅新表有记录时全部放入 `added`。两侧各一条才逐字段写入 `changed`。两侧都有记录且任一侧多于一条时，整组进入 `conflicts`，不按行序或相似度猜配，也不拆出推测的增删。`unchanged` 只计已抵消的条数。

## 输入边界与验证

- 默认逗号分隔，首条记录必须为表头，可带 UTF-8 BOM。支持 CRLF、LF、CR，双引号内允许逗号和换行，`""` 表示一个双引号。字段内的换行原样保留。引号规则参考 [RFC 4180 第 2 节](https://www.rfc-editor.org/rfc/rfc4180#section-2)。
- 显式映射后两表列名集合须完全一致，顺序任意。拒绝缺列、多列、重名或空白表头、空白键、字段数不符和不合法的引号。文件中的空白行也要通过校验。
- 键允许重复。非键字段允许空字符串，未填写和带引号的空字符串等价。保留前导零、非空值周围的空格和大小写。修改编号会改变所属分组，程序不跨编号推断关联。
- 两份输入均以完整的字符串载入内存。详细模式保留逐条记录，统计模式按不同的行保存计数，重复明细多时更省空间。行内容全部不同时，内存需求仍会随行数增长。报告含原始字段，按输入数据的权限保管。程序不修改原表。
- 下列命令可顺序用于本地或持续集成。检查覆盖库、命令行构建及 [黑盒测试](compare_test.mbt)。[CI](.github/workflows/ci.yml) 还会运行命令行，用 `diff` 将标准输出与 [expected.json](examples/expected.json) 逐字节核对。

```sh
moon fmt --check
moon check --frozen --deny-warn
moon build --frozen --deny-warn
moon test --frozen --deny-warn
```

[独立对照测试](oracle_test.mbt) 只用顺序扫描找首个未配对项。用 2 个键、每键 2 个可能值，生成所有 0 至 3 条记录的有序表，共 85 张。逐一交叉核对 7,225 对输入的抵消位置、两侧每条明细的分类、更改值和行数守恒。这个有限范围包含乱序、重复和空数据，不能替代对复杂 CSV 语法的单独检查。

可选的命令行集成测试需要 Python 3.9 以上标准库。完成默认目标的 `moon build` 后运行 `python -I -B scripts/cli_test.py`。它在临时目录测试退出码、输出通道、错误输入和原文件完整性，核对工具本身无需 Python。

## 许可与依赖

本项目采用 [MIT 许可](LICENSE)。解析、抵消、分组与报告逻辑在本仓库内实现。命令行使用 [MoonBit 标准库](https://github.com/moonbitlang/core) 的文件、环境及 UTF-8 接口，其中文件接口属于实验性 API。标准库适用其上游 [Apache-2.0 许可](https://github.com/moonbitlang/core/blob/main/LICENSE) 和 [NOTICE](https://github.com/moonbitlang/core/blob/main/NOTICE)。本仓库不附带标准库源码、编译器或编译产物。
