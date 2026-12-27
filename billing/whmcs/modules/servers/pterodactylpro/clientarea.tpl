{* 服务器名称等内容由客户自己填写，所有变量都必须转义。 *}
<div class="panel panel-default card mb-3">
    <div class="panel-heading card-header"><h3 class="panel-title card-title m-0">{$text.client_title|escape}</h3></div>
    <div class="panel-body card-body">
        {if $notice}
            <div class="alert alert-info">{$notice|escape}</div>
        {/if}
        {if $rows}
            <table class="table">
                <tbody>
                {foreach $rows as $label => $value}
                    <tr>
                        <th scope="row">{$label|escape}</th>
                        <td>{$value|escape}</td>
                    </tr>
                {/foreach}
                </tbody>
            </table>
        {/if}
        {if $loginUrl}
            <a href="{$loginUrl|escape}" target="_blank" rel="noopener" class="btn btn-primary">{$text.client_login|escape}</a>
        {/if}
        {if $panelUrl}
            <a href="{$panelUrl|escape}" target="_blank" rel="noopener" class="btn btn-default btn-outline-secondary">{$text.client_open|escape}</a>
        {/if}
    </div>
</div>
