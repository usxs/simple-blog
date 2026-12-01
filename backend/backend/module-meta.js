'use strict';

/**
 * 模块元数据：给 App / 第三方客户端提供「有哪些内容模块、每个模块有哪些字段」。
 * 这里只做只读描述，真正的读写仍然走 /api/sync、/api/save、/api/delete。
 */

const storage = require('./storage-db');

const MODULES = [
  {
    key: 'posts',
    label: '文章',
    kind: 'post',
    icon: 'book',
    singleton: false,
    fields: [
      { key: 'title', label: '标题', type: 'text', required: true },
      { key: 'id', label: '链接 ID', type: 'text', required: false, placeholder: '留空自动生成' },
      { key: 'date', label: '日期', type: 'date', required: false },
      { key: 'content', label: '正文', type: 'markdown', required: false },
      { key: 'tags', label: '标签', type: 'tags', required: false },
      { key: 'hidden', label: '隐藏', type: 'bool', required: false }
    ]
  },
  {
    key: 'moments',
    label: '瞬间',
    kind: 'moment',
    icon: 'message',
    singleton: false,
    fields: [
      { key: 'content', label: '内容', type: 'markdown', required: true },
      { key: 'date', label: '日期', type: 'date', required: false },
      { key: 'tag', label: '标签', type: 'text', required: false }
    ]
  },
  {
    key: 'comments',
    label: '评论',
    kind: 'comment',
    icon: 'bubble.left.and.bubble.right',
    singleton: false,
    fields: []
  },
  {
    key: 'tools',
    label: '工具',
    kind: 'config',
    icon: 'wrench',
    singleton: false,
    fields: [
      { key: 'title', label: '名称', type: 'text', required: true },
      { key: 'url', label: '链接', type: 'url', required: true },
      { key: 'icon', label: '图标', type: 'text', required: false },
      { key: 'desc', label: '描述', type: 'textarea', required: false }
    ]
  },
  {
    key: 'status',
    label: '状态',
    kind: 'config',
    icon: 'activity',
    singleton: false,
    fields: [
      { key: 'name', label: '名称', type: 'text', required: true },
      { key: 'url', label: '链接', type: 'url', required: true },
      { key: 'expectedCode', label: '期望状态码', type: 'text', required: false, placeholder: '200' }
    ]
  },
  {
    key: 'quirky',
    label: '奇奇怪怪',
    kind: 'config',
    icon: 'heart',
    singleton: false,
    fields: [
      { key: 'title', label: '名称', type: 'text', required: true },
      { key: 'url', label: '链接', type: 'url', required: true },
      { key: 'desc', label: '描述', type: 'textarea', required: false }
    ]
  }
];

function countOf(key) {
  try {
    const data = storage.getModuleData(key);
    return Array.isArray(data) ? data.length : 0;
  } catch (e) {
    return 0;
  }
}

function listModules() {
  return MODULES.map(function (m) {
    return Object.assign({}, m, { count: countOf(m.key) });
  });
}

module.exports = { listModules, MODULES };
